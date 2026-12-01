#!/usr/bin/env bash
# =============================================================================
# lib.sh - Small helpers shared by the lab scripts (sourced, not executed).
# =============================================================================
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Colours (disabled when output is not a terminal).
if [ -t 1 ]; then
  RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; BOLD=$'\033[1m'; RESET=$'\033[0m'
else
  RED=""; GREEN=""; YELLOW=""; BOLD=""; RESET=""
fi

ok()   { printf '  %s[ OK ]%s %s\n' "${GREEN}" "${RESET}" "$*"; }
bad()  { printf '  %s[RISK]%s %s\n' "${RED}" "${RESET}" "$*"; }
info() { printf '  %s[INFO]%s %s\n' "${YELLOW}" "${RESET}" "$*"; }

# inventory_hosts <env>  ->  prints "host role port" lines from the generated inventory.
inventory_hosts() {
  local inv="${ROOT}/ansible/inventories/$1/hosts.yml"
  [ -f "${inv}" ] || { echo "No inventory for '$1'. Run: make tf-apply ENV=$1" >&2; exit 1; }
  python3 - "${inv}" <<'PY'
import json, sys
text = open(sys.argv[1]).read()
data = json.loads(text[text.index("{"):])          # skip the comment header
for role, group in data["all"]["children"].items():
    for host, hv in group["hosts"].items():
        print(host, role, hv["ansible_port"], hv["ec2_instance_id"])
PY
}

# Common SSH options: non-interactive, short timeout, lab known_hosts file.
# -n: never read stdin (scripts call ssh inside `while read` loops).
SSH_OPTS=(-n -o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR
          -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=${ROOT}/.secrets/known_hosts")
