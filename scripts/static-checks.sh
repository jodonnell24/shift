#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"

terraform -chdir="${repo_root}/aws" fmt -check -recursive
terraform -chdir="${repo_root}/aws" init -backend=false
terraform -chdir="${repo_root}/aws" validate

bash -n "${repo_root}"/scripts/*.sh

ANSIBLE_CONFIG="${repo_root}/ansible/ansible.cfg" \
  ansible-playbook -i "${repo_root}/ansible/inventory.example.ini" \
  --syntax-check "${repo_root}/ansible/site.yml"

if command -v yamllint >/dev/null 2>&1; then
  yamllint "${repo_root}/ansible" "${repo_root}/workloads"
else
  echo "yamllint not found; skipped YAML lint."
fi

"${repo_root}/scripts/secret-scan.sh"
