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
nodeport_urls=()
while IFS= read -r url; do
  nodeport_urls+=("${url}")
done < <(
  terraform -chdir="${aws_dir}" output -json nginx_nodeport_urls \
    | jq -r 'to_entries | sort_by(.key)[] | .value'
)

if [[ "${#nodeport_urls[@]}" -ne 2 ]]; then
  echo "Expected two worker NodePort URLs, found ${#nodeport_urls[@]}." >&2
  exit 1
fi

mkdir -p "${proof_dir}"
proof_file="${PROOF_FILE:-${proof_dir}/phase2-$(date +%Y%m%d-%H%M%S).txt}"
validation_tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "${validation_tmp_dir}"' EXIT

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
    "kubectl get nodes -l node-role.kubernetes.io/worker=true -o custom-columns=ZONE:.metadata.labels.topology\\.kubernetes\\.io/zone --no-headers"
)"
unique_worker_zones="$(printf '%s\n' "${worker_zones}" | sed '/^$/d' | sort -u | wc -l | tr -d '[:space:]')"

if [[ "${expected_replicas}" -ne 2 || "${unique_nginx_nodes}" -ne 2 || "${unique_worker_zones}" -ne 2 ]]; then
  echo "Topology validation failed: replicas=${expected_replicas}, pod_nodes=${unique_nginx_nodes}, worker_zones=${unique_worker_zones}." >&2
  exit 1
fi

for index in "${!nodeport_urls[@]}"; do
  nodeport_url="${nodeport_urls[${index}]}"
  response_file="${validation_tmp_dir}/nginx-${index}.html"
  echo "Testing ${nodeport_url}..."
  curl -fsS --retry 12 --retry-delay 5 --retry-all-errors "${nodeport_url}" >"${response_file}"
  grep -q "Welcome to nginx" "${response_file}"
done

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
  for nodeport_url in "${nodeport_urls[@]}"; do
    echo
    echo "== curl nginx NodePort =="
    echo "URL: ${nodeport_url}"
    curl -fsS -I "${nodeport_url}"
  done
} | tee "${proof_file}"

echo
echo "Validation passed. Proof written to ${proof_file}"
