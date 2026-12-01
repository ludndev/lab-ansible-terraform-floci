#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh - Install every tool the lab needs, WITHOUT sudo.
# -----------------------------------------------------------------------------
# What : Installs Terraform, TFLint, Gitleaks, Trivy into ~/.local/bin and creates a
#        project-local Python virtualenv (.venv) with Ansible + linters.
# Why  : Every attendee gets the exact same, pinned tool versions.
#        "Works on my machine" is precisely what IaC is meant to kill,
#        so we apply the same idea to our own tooling.
# How  : Idempotent - running it twice only re-checks versions.
#        Usage:  ./scripts/bootstrap.sh        (or: make bootstrap)
# Prereqs: Docker (rootful), curl, unzip, python3, and either `uv` or `python3 -m venv`.
# =============================================================================
set -euo pipefail

# --- Pinned versions (bump deliberately, never "latest") ----------------------
TERRAFORM_VERSION="1.17.0"
TFLINT_VERSION="0.65.0"
GITLEAKS_VERSION="8.30.1"
# Trivy: never pin 0.69.4, 0.69.5, 0.69.6 or 0.70.0. Those were the malicious
# builds of the March 2026 supply chain attack (CVE-2026-33634). We pin a
# release published weeks ago and check its SHA-256 before installing it.
TRIVY_VERSION="0.76.1"

BIN_DIR="${HOME}/.local/bin"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENV_DIR="${PROJECT_ROOT}/.venv"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64) ARCH="amd64" ;;
  aarch64 | arm64) ARCH="arm64" ;;
  *) echo "Unsupported architecture: ${ARCH}" >&2; exit 1 ;;
esac

log() { printf '\033[1;34m[bootstrap]\033[0m %s\n' "$*"; }

mkdir -p "${BIN_DIR}"
case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *) log "WARNING: ${BIN_DIR} is not in your PATH. Add it to your shell profile." ;;
esac

# --- Helper: install a zipped single binary if the version differs ------------
# $1 = binary name, $2 = wanted version, $3 = download URL, $4 = command printing the version
install_zip_binary() {
  local name="$1" version="$2" url="$3" version_cmd="$4"
  if command -v "${name}" >/dev/null 2>&1 && eval "${version_cmd}" 2>/dev/null | grep -q "${version}"; then
    log "${name} ${version} already installed - skipping"
    return
  fi
  log "Installing ${name} ${version}"
  curl -fsSL "${url}" -o "${TMP_DIR}/${name}.zip"
  unzip -oq "${TMP_DIR}/${name}.zip" -d "${TMP_DIR}/${name}"
  install -m 0755 "${TMP_DIR}/${name}/${name}" "${BIN_DIR}/${name}"
}

# --- Terraform: the provisioning tool -----------------------------------------
install_zip_binary terraform "${TERRAFORM_VERSION}" \
  "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${ARCH}.zip" \
  "terraform version"

# --- TFLint: catches Terraform mistakes `terraform validate` does not ----------
install_zip_binary tflint "${TFLINT_VERSION}" \
  "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_${ARCH}.zip" \
  "tflint --version"

# --- Gitleaks: refuses commits that contain secrets (Zero Trust starts in Git) --
if command -v gitleaks >/dev/null 2>&1 && gitleaks version 2>/dev/null | grep -q "${GITLEAKS_VERSION}"; then
  log "gitleaks ${GITLEAKS_VERSION} already installed - skipping"
else
  log "Installing gitleaks ${GITLEAKS_VERSION}"
  GL_ARCH="x64"; [ "${ARCH}" = "arm64" ] && GL_ARCH="arm64"
  curl -fsSL "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${GL_ARCH}.tar.gz" \
    | tar -xz -C "${TMP_DIR}" gitleaks
  install -m 0755 "${TMP_DIR}/gitleaks" "${BIN_DIR}/gitleaks"
fi

# --- Trivy: scans Terraform for misconfigurations (open SG, no encryption...) ---
# A security tool is itself a supply chain target (Trivy was hijacked in 2026),
# so we verify the archive against the release checksums file before trusting it.
if command -v trivy >/dev/null 2>&1 && trivy --version 2>/dev/null | grep -q "Version: ${TRIVY_VERSION}"; then
  log "trivy ${TRIVY_VERSION} already installed - skipping"
else
  log "Installing trivy ${TRIVY_VERSION} (checksum verified)"
  TV_ARCH="64bit"; [ "${ARCH}" = "arm64" ] && TV_ARCH="ARM64"
  TV_FILE="trivy_${TRIVY_VERSION}_Linux-${TV_ARCH}.tar.gz"
  TV_URL="https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}"
  curl -fsSL "${TV_URL}/${TV_FILE}" -o "${TMP_DIR}/${TV_FILE}"
  curl -fsSL "${TV_URL}/trivy_${TRIVY_VERSION}_checksums.txt" -o "${TMP_DIR}/trivy_checksums.txt"
  (cd "${TMP_DIR}" && grep " ${TV_FILE}\$" trivy_checksums.txt | sha256sum -c --quiet -)
  tar -xzf "${TMP_DIR}/${TV_FILE}" -C "${TMP_DIR}" trivy
  install -m 0755 "${TMP_DIR}/trivy" "${BIN_DIR}/trivy"
fi

# --- Python virtualenv with Ansible ------------------------------------------
# A project-local venv keeps Ansible isolated from the system Python.
if command -v uv >/dev/null 2>&1; then
  log "Creating/updating .venv with uv"
  uv venv --quiet --allow-existing "${VENV_DIR}"
  uv pip install --quiet --python "${VENV_DIR}/bin/python" -r "${PROJECT_ROOT}/requirements.txt"
else
  log "Creating/updating .venv with python3 -m venv"
  python3 -m venv "${VENV_DIR}"
  "${VENV_DIR}/bin/pip" install --quiet --upgrade pip
  "${VENV_DIR}/bin/pip" install --quiet -r "${PROJECT_ROOT}/requirements.txt"
fi

# --- Ansible collections (modules we use that are not in ansible-core) ---------
log "Installing Ansible collections"
# Installed inside the repo (ansible/vendor) so the project is self-contained;
# ansible/ansible.cfg points collections_path at it.
ANSIBLE_COLLECTIONS_PATH="${PROJECT_ROOT}/ansible/vendor" \
  "${VENV_DIR}/bin/ansible-galaxy" collection install --upgrade \
  -r "${PROJECT_ROOT}/ansible/requirements.yml" \
  -p "${PROJECT_ROOT}/ansible/vendor" >/dev/null

# --- TFLint AWS ruleset plugin -------------------------------------------------
log "Initialising TFLint plugins"
(cd "${PROJECT_ROOT}/terraform" && tflint --init >/dev/null)

# --- Lab "VM" image used by Floci for EC2 instances -----------------------------
log "Building the lab Ubuntu VM image (floci-lab/ubuntu-vm:24.04)"
docker build --quiet -t floci-lab/ubuntu-vm:24.04 "${PROJECT_ROOT}/floci/images/ubuntu-vm" >/dev/null

log "Done. Versions:"
# `|| true`: `head` closes the pipe early, which pipefail would report as an error.
{ terraform version | head -1; } || true
{ tflint --version | head -1; } || true
{ "${VENV_DIR}/bin/ansible" --version | head -1; } || true
{ "${VENV_DIR}/bin/ansible-lint" --version 2>/dev/null | head -1; } || true
gitleaks version
{ trivy --version | head -1; } || true
log "Next: run 'make up' to start Floci."
