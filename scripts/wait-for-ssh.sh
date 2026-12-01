#!/usr/bin/env bash
# =============================================================================
# wait-for-ssh.sh <env> - Wait until every instance accepts SSH.
# -----------------------------------------------------------------------------
# "terraform apply" returns as soon as the API says the instance is running,
# but booting + key injection take a few more seconds (same on real AWS!).
# We poll instead of guessing a `sleep`. Root (fresh) or ops (hardened) both count.
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib.sh"
ENV="${1:-dev}"; TIMEOUT="${2:-180}"
KEY="${ROOT}/.secrets/${ENV}/bootstrap_ed25519"
mkdir -p "${ROOT}/.secrets"

while read -r host _role port _id; do
  start=$(date +%s)
  printf '  waiting for %s (port %s) ' "${host}" "${port}"
  until ssh "${SSH_OPTS[@]}" -i "${KEY}" -p "${port}" root@127.0.0.1 true 2>/dev/null \
     || ssh "${SSH_OPTS[@]}" -i "${KEY}" -p "${port}" ops@127.0.0.1 true 2>/dev/null; do
    if (( $(date +%s) - start > TIMEOUT )); then echo; bad "${host} not reachable after ${TIMEOUT}s"; exit 1; fi
    printf '.'; sleep 3
  done
  echo; ok "${host} accepts SSH"
done < <(inventory_hosts "${ENV}")
