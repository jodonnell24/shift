#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
inventory="${repo_root}/ansible/inventory.ini"

if [[ ! -f "${inventory}" ]]; then
  echo "Missing ${inventory}. Run terraform apply in aws/ first." >&2
  exit 1
fi

ANSIBLE_CONFIG="${repo_root}/ansible/ansible.cfg" \
  ansible-playbook -i "${inventory}" "${repo_root}/ansible/site.yml" "$@"

