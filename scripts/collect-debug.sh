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

mkdir -p "${proof_dir}"
debug_file="${proof_dir}/debug-$(date +%Y%m%d-%H%M%S).txt"

{
  echo "Phase 2 multi-AZ debug bundle"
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
  while IFS=$'\t' read -r worker_name worker_ip; do
    echo "== ${worker_name}: crictl ps -a =="
    ssh "${ssh_opts[@]}" "${ssh_user}@${worker_ip}" "sudo crictl ps -a" || true
    echo
    echo "== ${worker_name}: kubelet journal =="
    ssh "${ssh_opts[@]}" "${ssh_user}@${worker_ip}" "sudo journalctl -u kubelet --no-pager -n 250" || true
    echo
  done < <(
    terraform -chdir="${aws_dir}" output -json worker_public_ips \
      | jq -r 'to_entries | sort_by(.key)[] | [.key, .value] | @tsv'
  )
} | tee "${debug_file}"

echo
echo "Debug bundle written to ${debug_file}"
