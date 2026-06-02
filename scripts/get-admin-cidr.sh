#!/usr/bin/env bash
set -euo pipefail

ip="$(curl -fsSL https://checkip.amazonaws.com | tr -d '[:space:]')"
printf '%s/32\n' "${ip}"

