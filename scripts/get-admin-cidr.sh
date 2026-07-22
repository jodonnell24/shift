#!/usr/bin/env bash
set -euo pipefail

admin_ip="$(curl -fsSL https://checkip.amazonaws.com | tr -d '[:space:]')"
http_ip="$(curl -fsSL http://checkip.amazonaws.com | tr -d '[:space:]')"

printf 'allowed_admin_cidr = "%s/32"\n' "${admin_ip}"
printf 'allowed_http_cidr  = "%s/32"\n' "${http_ip}"
