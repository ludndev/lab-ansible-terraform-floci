#!/usr/bin/env bash
# =============================================================================
# reset.sh - EMERGENCY clean slate (if Floci or a demo run ends up in a weird state).
# -----------------------------------------------------------------------------
# Floci keeps its state in memory: restarting it forgets every resource. This
# script stops Floci, removes every container/network Floci created (they carry
# the io.floci label) and deletes the local Terraform state + generated files.
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/.."

docker compose down

containers=$(docker ps -aq --filter label=io.floci)
[ -n "${containers}" ] && docker rm -f ${containers} >/dev/null

# LAN forwarders started by `make expose`.
forwarders=$(docker ps -aq --filter label=zt-lab.expose)
[ -n "${forwarders}" ] && docker rm -f ${forwarders} >/dev/null

networks=$(docker network ls -q --filter label=io.floci)
[ -n "${networks}" ] && docker network rm ${networks} >/dev/null

# Local state, scoped to this project's own sub-directories only.
rm -rf -- ./terraform/terraform.tfstate.d ./.secrets
rm -f -- ./ansible/inventories/dev/hosts.yml ./ansible/inventories/staging/hosts.yml

echo "Clean slate. Next: make up && make tf-apply ENV=dev"
