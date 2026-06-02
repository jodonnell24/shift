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
worker_ip="$(terraform -chdir="${aws_dir}" output -raw worker_public_ip)"

mkdir -p "${proof_dir}"
debug_file="${proof_dir}/debug-$(date +%Y%m%d-%H%M%S).txt"

{
  echo "Phase 1 debug bundle"
  echo "Timestamp: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo
  echo "== terraform output =="
  terraform -chdir="${aws_dir}" output || true
  echo
  echo "== control: kubectl get nodes -o wide =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl get nodes -o wide" || true
  echo
  echo "== control: kube-system pods =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl -n kube-system get pods -o wide" || true
  echo
  echo "== control: calico-node daemonset =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "kubectl -n kube-system describe daemonset/calico-node" || true
  echo
  echo "== control: crictl ps -a =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "sudo crictl ps -a" || true
  echo
  echo "== control: kubelet journal =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${control_ip}" "sudo journalctl -u kubelet --no-pager -n 250" || true
  echo
  echo "== worker: crictl ps -a =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${worker_ip}" "sudo crictl ps -a" || true
  echo
  echo "== worker: kubelet journal =="
  ssh "${ssh_opts[@]}" "${ssh_user}@${worker_ip}" "sudo journalctl -u kubelet --no-pager -n 250" || true
} | tee "${debug_file}"

echo
echo "Debug bundle written to ${debug_file}"

