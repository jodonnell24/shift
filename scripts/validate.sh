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
nodeport_url="$(terraform -chdir="${aws_dir}" output -raw nginx_nodeport_url)"

mkdir -p "${proof_dir}"
proof_file="${PROOF_FILE:-${proof_dir}/phase1-$(date +%Y%m%d-%H%M%S).txt}"

echo "Applying nginx validation workload..."
ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl apply -f -" < "${workload}"

echo "Waiting for nginx rollout..."
ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" \
  "kubectl rollout status deployment/nginx-demo --timeout=180s"

echo "Testing ${nodeport_url}..."
curl -fsS --retry 12 --retry-delay 5 --retry-all-errors "${nodeport_url}" >/tmp/lift-shift-nginx.html
grep -q "Welcome to nginx" /tmp/lift-shift-nginx.html

{
  echo "Phase 1 validation proof"
  echo "Timestamp: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo
  echo "== kubectl get nodes -o wide =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl get nodes -o wide"
  echo
  echo "== kubectl get pods -A -o wide =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl get pods -A -o wide"
  echo
  echo "== curl nginx NodePort =="
  echo "URL: ${nodeport_url}"
  curl -fsS -I "${nodeport_url}"
} | tee "${proof_file}"

echo
echo "Validation passed. Proof written to ${proof_file}"

