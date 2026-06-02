#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
cd "${repo_root}"

bad_files="$(
  find . -type f \
    \( -name '*.tfstate' -o -name '*.tfstate.*' -o -name '*.pem' -o -name '*.key' -o -name 'id_rsa' -o -name 'id_ed25519' -o -name '*kubeconfig*' -o -name '*vault*' \) \
    -not -path './.git/*' \
    -not -path './aws/.terraform/*' \
    -not -path './proof/*' |
  while IFS= read -r file; do
    if git check-ignore -q -- "${file}"; then
      continue
    fi
    printf '%s\n' "${file}"
  done
)"

if [[ -n "${bad_files}" ]]; then
  echo "Potential secret/state files found:" >&2
  echo "${bad_files}" >&2
  exit 1
fi

if command -v rg >/dev/null 2>&1; then
  if rg --hidden \
    --glob '!.git/**' \
    --glob '!aws/.terraform/**' \
    --glob '!proof/**' \
    --glob '!scripts/secret-scan.sh' \
    -n \
    -e 'AKIA[0-9A-Z]{16}' \
    -e 'aws_secret_access_key[[:space:]]*=' \
    -e 'BEGIN (RSA|DSA|EC|OPENSSH) PRIVATE KEY' \
    -e 'github_token[[:space:]]*=' \
    .; then
    echo "Potential secret content found." >&2
    exit 1
  fi
else
  echo "rg not found; skipped content-pattern scan." >&2
fi

echo "Secret/state scan passed."
