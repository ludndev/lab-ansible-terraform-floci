#!/usr/bin/env bash
# =============================================================================
# doctor.sh - Check the prerequisites before the demo (run it the day before!).
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib.sh"
fail=0
check() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fail=1; fi; }

check "docker daemon reachable"                     "docker info"
check "docker is rootful (needed for SG enforcement)" "! docker info --format '{{.SecurityOptions}}' | grep -q rootless"
check "terraform >= 1.10"                           "terraform version -json | python3 -c 'import json,sys;v=json.load(sys.stdin)[\"terraform_version\"].split(\".\");sys.exit(0 if (int(v[0]),int(v[1]))>=(1,10) else 1)'"
check "tflint installed"                            "command -v tflint"
check "gitleaks installed"                          "command -v gitleaks"
check ".venv with ansible-core"                     "test -x '${ROOT}/.venv/bin/ansible-playbook'"
check "ansible collections installed"               "test -d '${ROOT}/ansible/vendor/ansible_collections/amazon/aws'"
check "lab VM image built"                          "docker image inspect floci-lab/ubuntu-vm:24.04"
check "Floci API answers on :4566"                  "curl -fs http://localhost:4566/_floci/health"

gw=$(docker network inspect bridge -f '{{(index .IPAM.Config 0).Gateway}}' 2>/dev/null)
if [ "${gw}" = "172.17.0.1" ]; then
  ok "Docker bridge gateway is 172.17.0.1 (matches admin_cidrs)"
else
  bad "Docker bridge gateway is '${gw}': set admin_cidrs (terraform/envs/*.tfvars) and firewall_ssh_allowed_cidrs (ansible/group_vars/all.yml) to ${gw}/32"
  fail=1
fi
exit ${fail}
