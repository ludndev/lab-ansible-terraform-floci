#!/usr/bin/env bash
# lab-ssh.sh <env> <host> - open an SSH session on a lab instance as the "ops" admin.
# Falls back to root before hardening (when ops does not exist yet).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
ENV="${1:-dev}"; HOST="${2:-web-01}"
KEY="${ROOT}/.secrets/${ENV}/bootstrap_ed25519"

port=$(inventory_hosts "${ENV}" | awk -v h="${HOST}" '$1==h {print $3}')
[ -n "${port}" ] || { echo "Unknown host '${HOST}' in ${ENV}" >&2; exit 1; }

user=ops
ssh "${SSH_OPTS[@]}" -i "${KEY}" -p "${port}" ops@127.0.0.1 true 2>/dev/null || user=root
echo "Connecting to ${HOST} (127.0.0.1:${port}) as ${user}"
exec ssh -i "${KEY}" -p "${port}" -o StrictHostKeyChecking=accept-new \
  -o "UserKnownHostsFile=${ROOT}/.secrets/known_hosts" "${user}@127.0.0.1"
