#!/usr/bin/env bash
# =============================================================================
# probe.sh - What does a FOREIGN machine in the same network see?
# -----------------------------------------------------------------------------
# Starts a throw-away container on the Docker bridge (not a member of any
# Security Group, like an attacker who landed in the network) and tries to
# reach every tier. Expected with Zero Trust:
#   web:80   -> reachable (public entry point, by design)
#   web:22   -> blocked   (SSH only from the admin address)
#   app:8080 -> blocked   (only the web tier may call the app)
#   app:22   -> blocked
# Usage: ./scripts/probe.sh <env>
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib.sh"
ENV="${1:-dev}"
APP_PORT=8080

# IP of an instance on the Docker bridge (where Floci enforces the Security Groups).
bridge_ip() { docker inspect -f '{{.NetworkSettings.Networks.bridge.IPAddress}}' "floci-aws-sg-$1" 2>/dev/null; }

targets=()
while read -r host role _port id; do
  ip=$(bridge_ip "${id}")
  if [ "${role}" = "web" ]; then targets+=("${host}:${ip}:80" "${host}:${ip}:22")
  else targets+=("${host}:${ip}:${APP_PORT}" "${host}:${ip}:22"); fi
done < <(inventory_hosts "${ENV}")

printf '%sProbing from an untrusted container on the Docker bridge...%s\n' "${BOLD}" "${RESET}"
# busybox nc -z: just test the TCP handshake, 3 s timeout.
docker run --rm --network bridge busybox:1.37 sh -c '
  for t in '"${targets[*]}"'; do
    host=${t%%:*}; rest=${t#*:}; ip=${rest%%:*}; port=${rest#*:}
    if nc -z -w 3 "$ip" "$port" 2>/dev/null; then echo "OPEN    $host $ip:$port"; else echo "BLOCKED $host $ip:$port"; fi
  done' | while read -r state host addr; do
    port=${addr##*:}
    expected="BLOCKED"; [[ "${host}" == web-* && "${port}" == "80" ]] && expected="OPEN"
    if [ "${state}" = "${expected}" ]; then ok "${state} ${host} ${addr} (expected)"; else bad "${state} ${host} ${addr} (expected ${expected})"; fi
  done
