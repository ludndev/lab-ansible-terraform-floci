#!/usr/bin/env bash
# =============================================================================
# expose.sh - Publish the demo web entry point (web-01:80) on a host address.
# -----------------------------------------------------------------------------
# What: starts a tiny TCP forwarder (socat) that listens on <addr>:<port> of
#       this machine and relays to port 80 of the first web instance.
# Why:  Floci instances only live on the Docker bridge (172.17.0.x), so other
#       machines of the LAN cannot reach them. On real AWS, the web tier would
#       get a public IP or sit behind a load balancer instead.
#       Floci quirk: remove this script on real AWS.
# How:  the forwarder is a normal client on the bridge, so the web Security
#       Group still decides (it allows 80 from anywhere, by design). Only the
#       public entry point is published: the app tier (8080) and SSH stay private.
#
# Usage: ./scripts/expose.sh <env> <addr> <port>   (add "--stop" to remove it)
#   make expose EXPOSE_ADDR=192.168.1.50        # LAN
#   make unexpose
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ENV="${1:-dev}"
ADDR="${2:-127.0.0.1}"
PORT="${3:-80}"
NAME="zt-lab-expose-${ENV}"
# Pinned image, never :latest.
IMAGE="alpine/socat:1.8.0.3"

if [ "${4:-}" = "--stop" ]; then
  docker rm -f "${NAME}" >/dev/null 2>&1 && ok "Stopped ${NAME}" || info "${NAME} was not running"
  exit 0
fi

# Least exposure: refuse "all interfaces"; name the one interface you mean.
if [ "${ADDR}" = "0.0.0.0" ] || [ "${ADDR}" = "::" ]; then
  bad "Refusing to listen on every interface (${ADDR}). Pass one address, e.g. EXPOSE_ADDR=192.168.1.50"
  exit 1
fi
if ! ip -o addr show | grep -q " ${ADDR}/"; then
  bad "${ADDR} is not an address of this machine (see: ip -br addr)"
  exit 1
fi

# First web instance of the inventory, and its IP on the Docker bridge.
read -r host _role _port id < <(inventory_hosts "${ENV}" | awk '$2 == "web"' | head -n1)
[ -n "${id:-}" ] || { bad "No web instance in the ${ENV} inventory"; exit 1; }
target_ip=$(docker inspect -f '{{.NetworkSettings.Networks.bridge.IPAddress}}' "floci-aws-sg-${id}")

# Recreate it every time: instance IPs change when Terraform recreates them.
docker rm -f "${NAME}" >/dev/null 2>&1 || true
# The forwarder itself is hardened: no capabilities, read-only filesystem,
# non-root user, unprivileged port inside the container.
docker run -d --name "${NAME}" --label zt-lab.expose="${ENV}" \
  --restart unless-stopped --network bridge \
  --read-only --cap-drop ALL --security-opt no-new-privileges --user 65534:65534 \
  -p "${ADDR}:${PORT}:8080" \
  "${IMAGE}" -d TCP-LISTEN:8080,fork,reuseaddr "TCP:${target_ip}:80" >/dev/null

ok "${host} (${target_ip}:80) published on http://${ADDR}:${PORT}/"
info "Anyone who can reach ${ADDR} sees the demo site. Stop it with: make unexpose"
