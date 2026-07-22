#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
aws_dir="${repo_root}/aws"
workload="${repo_root}/workloads/nginx-nodeport.yaml"
proof_dir="${repo_root}/proof"
ssh_key="${SSH_KEY:-${HOME}/.ssh/id_ed25519}"
ssh_user="${SSH_USER:-ubuntu}"
ssh_opts=(-i "${ssh_key}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

control_ip="$(terraform -chdir="${aws_dir}" output -raw control_public_ip)"
aws_region="$(terraform -chdir="${aws_dir}" output -raw aws_region)"
aws_profile="$(terraform -chdir="${aws_dir}" output -raw aws_profile)"
nginx_url="$(terraform -chdir="${aws_dir}" output -raw nginx_url)"
target_group_arn="$(terraform -chdir="${aws_dir}" output -raw nginx_target_group_arn)"
http_test_from_control_plane="${HTTP_TEST_FROM_CONTROL_PLANE:-false}"

mkdir -p "${proof_dir}"
proof_file="${PROOF_FILE:-${proof_dir}/phase2-$(date +%Y%m%d-%H%M%S).txt}"
validation_tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "${validation_tmp_dir}"' EXIT

healthy_target_count() {
  aws elbv2 describe-target-health \
    --profile "${aws_profile}" \
    --region "${aws_region}" \
    --target-group-arn "${target_group_arn}" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" \
    --output text
}

wait_for_healthy_targets() {
  local expected="$1"
  local actual="0"

  for _ in $(seq 1 60); do
    if actual="$(healthy_target_count 2>/dev/null)" && [[ "${actual}" == "${expected}" ]]; then
      return 0
    fi
    sleep 5
  done

  echo "Expected ${expected} healthy NLB targets, found ${actual}." >&2
  return 1
}

http_get() {
  if [[ "${http_test_from_control_plane}" == "true" ]]; then
    ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
      "curl -fsS --retry 18 --retry-delay 5 --retry-all-errors ${nginx_url}"
  else
    curl -fsS --retry 18 --retry-delay 5 --retry-all-errors "${nginx_url}"
  fi
}

http_head() {
  if [[ "${http_test_from_control_plane}" == "true" ]]; then
    ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "curl -fsS -I ${nginx_url}"
  else
    curl -fsS -I "${nginx_url}"
  fi
}

echo "Applying nginx validation workload..."
ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl apply -f -" < "${workload}"

echo "Waiting for nginx rollout..."
ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
  "kubectl rollout status deployment/nginx-demo --timeout=180s"

expected_replicas="$(
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
    "kubectl get deployment/nginx-demo -o jsonpath='{.spec.replicas}'"
)"

nginx_nodes="$(
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
    "kubectl get pods -l app=nginx-demo -o custom-columns=NODE:.spec.nodeName --no-headers"
)"
unique_nginx_nodes="$(printf '%s\n' "${nginx_nodes}" | sed '/^$/d' | sort -u | wc -l | tr -d '[:space:]')"

worker_zones="$(
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
    "kubectl get nodes -l node-role.kubernetes.io/worker=true -o json | jq -r '.items[].metadata.labels[\"topology.kubernetes.io/zone\"]'"
)"
unique_worker_zones="$(printf '%s\n' "${worker_zones}" | sed '/^$/d' | sort -u | wc -l | tr -d '[:space:]')"

if [[ "${expected_replicas}" -ne 2 || "${unique_nginx_nodes}" -ne 2 || "${unique_worker_zones}" -ne 2 ]]; then
  echo "Topology validation failed: replicas=${expected_replicas}, pod_nodes=${unique_nginx_nodes}, worker_zones=${unique_worker_zones}." >&2
  exit 1
fi

echo "Waiting for both NLB targets to become healthy..."
wait_for_healthy_targets 2

response_file="${validation_tmp_dir}/nginx.html"
echo "Testing stable endpoint ${nginx_url}..."
http_get >"${response_file}"
grep -q "Welcome to nginx" "${response_file}"

{
  echo "Phase 2 multi-AZ validation proof"
  echo "Timestamp: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo
  echo "== kubectl get nodes with topology labels =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
    "kubectl get nodes -o wide -L topology.kubernetes.io/region,topology.kubernetes.io/zone"
  echo
  echo "== kubectl get pods -A -o wide =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl get pods -A -o wide"
  echo
  echo "== kubectl get pod disruption budget =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl get poddisruptionbudget/nginx-demo"
  echo
  echo "== NLB target health =="
  aws elbv2 describe-target-health \
    --profile "${aws_profile}" \
    --region "${aws_region}" \
    --target-group-arn "${target_group_arn}" \
    --query 'TargetHealthDescriptions[].{Target:Target.Id,State:TargetHealth.State,Reason:TargetHealth.Reason}' \
    --output table
  echo
  echo "== curl stable nginx endpoint =="
  echo "URL: ${nginx_url}"
  http_head
} | tee "${proof_file}"

echo
echo "Validation passed. Proof written to ${proof_file}"
