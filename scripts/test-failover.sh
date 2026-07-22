#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
aws_dir="${repo_root}/aws"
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

IFS=$'\t' read -r worker_key worker_node worker_instance_id < <(
  terraform -chdir="${aws_dir}" output -json worker_targets \
    | jq -r 'to_entries | sort_by(.key)[0] | [.key, .value.node_name, .value.instance_id] | @tsv'
)

if [[ -z "${worker_key}" || -z "${worker_node}" || -z "${worker_instance_id}" ]]; then
  echo "Unable to resolve the worker selected for the failover demonstration." >&2
  exit 1
fi

mkdir -p "${proof_dir}"
proof_file="${PROOF_FILE:-${proof_dir}/phase2-failover-$(date +%Y%m%d-%H%M%S).txt}"
exec > >(tee "${proof_file}") 2>&1

worker_cordoned=false

remote_kubectl() {
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl $*"
}

healthy_target_count() {
  aws elbv2 describe-target-health \
    --profile "${aws_profile}" \
    --region "${aws_region}" \
    --target-group-arn "${target_group_arn}" \
    --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" \
    --output text
}

target_state() {
  aws elbv2 describe-target-health \
    --profile "${aws_profile}" \
    --region "${aws_region}" \
    --target-group-arn "${target_group_arn}" \
    --targets "Id=${worker_instance_id}" \
    --query 'TargetHealthDescriptions[0].TargetHealth.State' \
    --output text
}

http_get() {
  if [[ "${http_test_from_control_plane}" == "true" ]]; then
    ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
      "curl -fsS --retry 12 --retry-delay 5 --retry-all-errors ${nginx_url}"
  else
    curl -fsS --retry 12 --retry-delay 5 --retry-all-errors "${nginx_url}"
  fi
}

wait_for_healthy_target_count() {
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

wait_for_selected_target_state() {
  local expected="$1"
  local actual="unknown"

  for _ in $(seq 1 60); do
    if actual="$(target_state 2>/dev/null)" && [[ "${actual}" == "${expected}" ]]; then
      return 0
    fi
    sleep 5
  done

  echo "Expected ${worker_node} target state ${expected}, found ${actual}." >&2
  return 1
}

wait_for_ready_replicas() {
  local expected="$1"
  local actual="0"

  for _ in $(seq 1 60); do
    actual="$(remote_kubectl "get deployment/nginx-demo -o jsonpath='{.status.readyReplicas}'" 2>/dev/null || true)"
    actual="${actual:-0}"
    if [[ "${actual}" == "${expected}" ]]; then
      return 0
    fi
    sleep 5
  done

  echo "Expected ${expected} Ready nginx replicas, found ${actual}." >&2
  return 1
}

cleanup() {
  if [[ "${worker_cordoned}" == "true" ]]; then
    echo "Cleanup: ensuring ${worker_node} is uncordoned..."
    remote_kubectl "uncordon ${worker_node}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

echo "Phase 2 automated failover proof"
echo "Timestamp: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "Selected worker: ${worker_node} (${worker_key})"
echo "Stable endpoint: ${nginx_url}"
echo

echo "== Baseline: both targets healthy and two replicas Ready =="
wait_for_healthy_target_count 2
wait_for_ready_replicas 2
remote_kubectl "get pods -l app=nginx-demo -o wide"
aws elbv2 describe-target-health \
  --profile "${aws_profile}" \
  --region "${aws_region}" \
  --target-group-arn "${target_group_arn}" \
  --query 'TargetHealthDescriptions[].{Target:Target.Id,State:TargetHealth.State}' \
  --output table
http_get | grep -q "Welcome to nginx"

echo
echo "== Disruption: drain ${worker_node} =="
worker_cordoned=true
remote_kubectl "drain ${worker_node} --ignore-daemonsets --delete-emptydir-data --timeout=300s"

echo "Waiting for one Ready replica and one healthy NLB target..."
wait_for_ready_replicas 1
wait_for_selected_target_state unhealthy
wait_for_healthy_target_count 1

remote_kubectl "get pods -l app=nginx-demo -o wide"
aws elbv2 describe-target-health \
  --profile "${aws_profile}" \
  --region "${aws_region}" \
  --target-group-arn "${target_group_arn}" \
  --query 'TargetHealthDescriptions[].{Target:Target.Id,State:TargetHealth.State,Reason:TargetHealth.Reason}' \
  --output table

echo "Confirming the same NLB URL remains available through the healthy worker..."
for attempt in 1 2 3 4 5; do
  http_get | grep -q "Welcome to nginx"
  echo "Failover request ${attempt}: HTTP content verified"
done

echo
echo "== Recovery: uncordon ${worker_node} =="
remote_kubectl "uncordon ${worker_node}"
worker_cordoned=false

wait_for_ready_replicas 2
wait_for_selected_target_state healthy
wait_for_healthy_target_count 2

remote_kubectl "get pods -l app=nginx-demo -o wide"
aws elbv2 describe-target-health \
  --profile "${aws_profile}" \
  --region "${aws_region}" \
  --target-group-arn "${target_group_arn}" \
  --query 'TargetHealthDescriptions[].{Target:Target.Id,State:TargetHealth.State}' \
  --output table
http_get | grep -q "Welcome to nginx"

echo
echo "Failover validation passed. Proof written to ${proof_file}"
