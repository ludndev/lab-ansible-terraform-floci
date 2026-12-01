#!/usr/bin/env bash
# =============================================================================
# audit.sh - Security snapshot of every server, as an attacker / auditor sees it.
# -----------------------------------------------------------------------------
# Run it BEFORE hardening (lots of red) and AFTER (all green): it is the
# "before/after photo" of the demo.  Usage: ./scripts/audit.sh <env>
# Read-only: it only tries to connect and reads configuration.
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib.sh"

ENV="${1:-dev}"
KEY="${ROOT}/.secrets/${ENV}/bootstrap_ed25519"
mkdir -p "${ROOT}/.secrets"

# A tiny askpass helper lets ssh try a password non-interactively (no sshpass needed).
ASKPASS="$(mktemp)"; trap 'rm -f "${ASKPASS}"' EXIT
printf '#!/bin/sh\necho toor\n' > "${ASKPASS}"; chmod 700 "${ASKPASS}"

while read -r host role port _id; do
  printf '\n%s== %s (%s) - 127.0.0.1:%s ==%s\n' "${BOLD}" "${host}" "${role}" "${port}" "${RESET}"

  # 1. Which authentication methods does the server offer to strangers?
  methods=$(ssh "${SSH_OPTS[@]}" -p "${port}" -o PreferredAuthentications=none -o PubkeyAuthentication=no \
            nobody@127.0.0.1 true 2>&1 | grep -o 'Permission denied (.*)' || true)
  if [[ "${methods}" == *password* || "${methods}" == *keyboard* ]]; then
    bad "SSH offers password authentication: ${methods}"
  else
    ok  "SSH offers key-based authentication only: ${methods}"
  fi

  # 2. Can root log in with the well-known weak password?
  if SSH_ASKPASS="${ASKPASS}" SSH_ASKPASS_REQUIRE=force setsid -w ssh -o ConnectTimeout=5 -o LogLevel=ERROR \
       -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=${ROOT}/.secrets/known_hosts" \
       -o PreferredAuthentications=password -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 \
       -p "${port}" root@127.0.0.1 true </dev/null >/dev/null 2>&1; then
    bad "root logs in with password 'toor' (brute-force target #1)"
  else
    ok  "root cannot log in with a password"
  fi

  # 3. Can root log in with a key?
  if ssh "${SSH_OPTS[@]}" -i "${KEY}" -p "${port}" root@127.0.0.1 true 2>/dev/null; then
    bad "root logs in over SSH (no accountability, full power)"
    login=(root@127.0.0.1); SUDO=""
  else
    ok  "root SSH login refused"
    login=(ops@127.0.0.1); SUDO="sudo -n"
  fi

  # 4. Look inside (as root before hardening, as the ops admin after).
  inside=$(ssh "${SSH_OPTS[@]}" -i "${KEY}" -p "${port}" "${login[@]}" "
      stat -c '%a' /etc/shadow
      dpkg -s telnet >/dev/null 2>&1 && echo telnet=yes || echo telnet=no
      ${SUDO} awk -F: '\$1==\"legacy\"{print \"legacy=\" substr(\$2,1,1)}' /etc/shadow
      ${SUDO} sshd -T 2>/dev/null | grep -E '^(x11forwarding|maxauthtries|allowgroups) '
      systemctl is-active fail2ban 2>/dev/null | sed 's/^/fail2ban=/'
    " 2>/dev/null)
  if [ -z "${inside}" ]; then info "could not log in to inspect the system"; continue; fi

  shadow_mode=$(sed -n 1p <<<"${inside}")
  [[ "${shadow_mode}" == "640" ]] && ok "/etc/shadow mode ${shadow_mode}" \
                                  || bad "/etc/shadow mode ${shadow_mode} (password hashes readable by everyone)"
  grep -q 'telnet=yes' <<<"${inside}" && bad "telnet (cleartext protocol) is installed" || ok "no telnet client"
  grep -q 'legacy=!' <<<"${inside}" && ok "legacy account locked" || bad "legacy account has a usable password"
  grep -q 'x11forwarding yes' <<<"${inside}" && bad "X11 forwarding enabled" || ok "X11 forwarding disabled"
  grep -q 'maxauthtries 3' <<<"${inside}" && ok "MaxAuthTries 3" \
                                          || bad "$(grep maxauthtries <<<"${inside}") (brute force friendly)"
  grep -q '^allowgroups' <<<"${inside}" && ok "SSH restricted to group: $(grep allowgroups <<<"${inside}" | cut -d' ' -f2)" \
                                        || bad "any local account may SSH in (no AllowGroups)"
  grep -q 'fail2ban=active' <<<"${inside}" && ok "fail2ban active" || bad "no brute-force protection (fail2ban)"
done < <(inventory_hosts "${ENV}")
echo
