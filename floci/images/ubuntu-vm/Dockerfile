# =============================================================================
# floci-lab/ubuntu-vm:24.04 - the "AMI" our EC2 instances boot from.
# -----------------------------------------------------------------------------
# What : Ubuntu 24.04 with systemd as PID 1 + OpenSSH + Python 3.
# Why  : Floci runs each EC2 instance as a Docker container. Plain distro images
#        have no init system and no sshd, so they do not behave like a VM.
#        This image makes an instance look like a fresh cloud VM: systemd
#        services, an SSH daemon, Python for Ansible.
#
# INSECURE ON PURPOSE (this is the "before" state of the demo):
#   - root may log in over SSH
#   - password authentication is enabled
#   - root has a weak password ("toor")
#   - a useless "legacy" service account with a shell and a password exists
#   - telnet + ftp clients (legacy cleartext tools) are installed
#   - /etc/shadow is world-readable (password hashes exposed)
# The Ansible hardening roles fix every one of these points.
# NEVER use this image outside the lab.
#
# Floci references this image through floci/image-catalog.yaml (AMI ami-lab-ubuntu2404).
# =============================================================================
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    container=docker

# Base packages: systemd (init), openssh (remote access), python3 (Ansible needs it on the target).
# telnet/ftp are deliberately installed so the hardening can remove them.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus \
      openssh-server openssh-client \
      python3 python3-apt sudo ca-certificates iproute2 curl procps less \
      telnet ftp \
 && rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin \
 # An old timestamp tells apt clients (Ansible's cache_valid_time) the index is stale.
 && touch -d "2000-01-01" /var/lib/apt/lists

# Mask units that make no sense inside a container (no TTYs, no logind session management).
RUN systemctl enable ssh \
 && systemctl mask systemd-logind.service getty.target console-getty.service \
      systemd-udevd.service systemd-udevd-kernel.socket systemd-udevd-control.socket

# --- Weak defaults (to be fixed by Ansible) -----------------------------------
RUN printf 'PermitRootLogin yes\nPasswordAuthentication yes\nX11Forwarding yes\nMaxAuthTries 10\n' \
      > /etc/ssh/sshd_config.d/00-cloud-image-defaults.conf \
 && echo 'root:toor' | chpasswd \
 && useradd --create-home --shell /bin/bash legacy \
 && echo 'legacy:legacy123' | chpasswd \
 && chmod 0644 /etc/shadow

# systemd expects this signal to shut down cleanly.
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
