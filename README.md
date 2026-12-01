# Zero Trust Lab - Terraform + Ansible on a local AWS (Floci)

> Provision an AWS-like environment with **Terraform**, then make it **Zero Trust**
> with **Ansible**: hardened SSH, least privilege, deny-by-default network,
> secrets from a vault, verification as code. Everything runs on your laptop,
> for free, with no AWS account, thanks to **[Floci](https://github.com/floci-io/floci)**.

```
           ┌──────────────── your laptop ───────────────────────────────────────────┐
           │                                                                          │
 terraform ──► Floci :4566 (AWS API emulator)                                           │
           │       │  creates                                                         │
           │       ▼                                                                  │
           │   VPC zt-lab-dev ─ Security Groups (enforced with nftables)              │
           │     ├─ web-01  (container "VM")  nginx :80  ──token──►  app-01 :8080     │
           │     └─ app-01  (container "VM")  zt-app API (401 without token)          │
           │   SSM Parameter Store: /zt-lab/dev/app/api_token (random, encrypted)     │
           │                                                                          │
 ansible ──► ssh 127.0.0.1:22xx ─► users · ssh_hardening · os_baseline · firewall ·   │
           │                       intrusion_detection · app_service · web_proxy      │
           └──────────────────────────────────────────────────────────────────────────┘
```

## Who is this for?
Developers who know how to code but are new to DevOps. Every file is commented
(**What / Why / How**) and every security control is tied to a Zero Trust principle.

## Prerequisites
- Linux or macOS with **Docker** (rootful - needed for Security Group enforcement)
- `curl`, `unzip`, `python3` (3.10+), optionally `uv`
- ~2 GB free RAM. No AWS account. No sudo needed (tools go to `~/.local/bin`).

## Quickstart (10 minutes)
```bash
make bootstrap      # install Terraform, TFLint, Trivy, Gitleaks, Ansible (.venv), build the "AMI"
make up             # start Floci on localhost:4566
make doctor         # every line must be [ OK ]
make tf-apply       # Terraform: VPC, security groups, key, 2 instances, secret -> inventory
make audit          # BEFORE: a lot of [RISK]
make harden-check   # dry run: what Ansible WOULD change (--check --diff)
make harden         # apply the Zero Trust baseline
make harden         # again: changed=0 -> idempotent
make audit          # AFTER: everything [ OK ]
make deploy         # nginx proxy -> token-protected internal API
make verify         # every security claim asserted
make probe          # what an intruder in the network can reach
make destroy        # remove everything
```
`make help` lists all targets. Use `ENV=staging` for the second environment
(3 instances, `hardening_level: strict`).

## Showing the demo site to other machines (LAN)
Floci instances live on the Docker bridge (`172.17.0.x`), so only your laptop can
reach them. To open the demo site from another machine:
```bash
make expose EXPOSE_ADDR=192.168.1.50   # your LAN address (ip -br addr)
# -> http://192.168.1.50/  and  http://192.168.1.50/api/
make unexpose                             # stop publishing
```
`scripts/expose.sh` starts a hardened `socat` forwarder (no capabilities,
read-only, non-root) from `EXPOSE_ADDR:EXPOSE_PORT` (default port 80) to
`web-01:80`. Only the public entry point is published: the app tier (8080), SSH and
the Floci API (4566) stay private, and the web Security Group still applies. The
script refuses `0.0.0.0`: name the one interface you mean. Re-run `make expose`
after a new `make tf-apply` (instance IPs change); `make destroy` and `make reset`
remove the forwarder. On real AWS you would use a public IP or a load balancer.

## Repository tour
| Path | What it is |
|---|---|
| `Makefile` | Single entry point, every command |
| `docker-compose.yml` | Floci (pinned), Docker socket, SG enforcement, custom AMI catalog |
| `floci/images/ubuntu-vm/` | The "AMI": Ubuntu 24.04 + systemd + sshd, **insecure on purpose** |
| `terraform/` | Root module, `modules/{network,security_groups,compute}`, `envs/*.tfvars` |
| `ansible/harden.yml` | Zero Trust baseline (tags: `users ssh os firewall detection`) |
| `ansible/deploy.yml` | Demo app: `app_service` + `web_proxy` |
| `ansible/verify.yml` | Assertions = security tests |
| `ansible/group_vars/` | The security **policy** as data |
| `scripts/` | bootstrap, inventory generator, audit, probe, doctor, reset |

## How Terraform hands over to Ansible
1. `terraform apply` creates instances tagged `Role=web|app` and outputs them.
2. `scripts/gen_inventory.py` reads `terraform output -json`, asks Docker for each
   instance's SSH port, writes `ansible/inventories/<env>/hosts.yml`.
3. `scripts/wait-for-ssh.sh` waits until every instance accepts SSH.

On real AWS you would replace step 2 with the `amazon.aws.aws_ec2` dynamic inventory
plugin (groups by tag), and connect through a bastion or SSM Session Manager.

## Lab vs. real VM: what is staged instead of enforced
Floci instances are **containers**, so they share the host kernel. The roles detect
it (`hardening_container_mode`) and, for kernel-level controls, **render the
configuration without applying it** (with a message explaining why):

| Control | VM | Floci container |
|---|---|---|
| SSH hardening, users, sudo, file permissions, packages, fail2ban, journald | applied | applied |
| Security Groups (network segmentation) | AWS | **applied** (Floci nftables per instance) |
| Host firewall ufw | applied (enabled) | rules staged in `/etc/ufw/user.rules` (`sudo ufw show added`), not enabled |
| sysctl kernel parameters | applied | rendered to `/etc/sysctl.d/`, not applied |
| auditd | applied | skipped |
| Docker Engine (opt-in, `docker_enabled`) | running, hardened `daemon.json` | installed + `daemon.json` validated, dockerd not started |
| systemd sandboxing of `zt-app` | ~20 directives | `User=`, `NoNewPrivileges`, `CapabilityBoundingSet` |

## Emulator quirks (isolated and commented in the code)
- `referenced_security_group_id` comes back as `<account>/<sg-id>` -> `ignore_changes` in `security_groups`.
- No disks -> no `encrypted = true` on `root_block_device` (would drift).
- Floci caches the AMI image: after rebuilding `floci-lab/ubuntu-vm`, run `make destroy && make down && make up`.
- Use Floci **2.4.0+** (2.3.0 leaves SG helper containers behind on destroy).
- SSH ports (`0.0.0.0:22xx`) are published by Floci on all interfaces: run the lab on a trusted network.

## Troubleshooting
| Symptom | Fix |
|---|---|
| `make doctor` says bridge gateway is not 172.17.0.1 | set `admin_cidrs` (tfvars) and `firewall_ssh_allowed_cidrs` (group_vars/all.yml) to `<gateway>/32` |
| `Permission denied (publickey)` right after apply | instances still booting: `make inventory` (waits for SSH) |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | instances were recreated: `rm .secrets/known_hosts` |
| Anything weird with Floci | `make reset && make up && make tf-apply` (clean slate) |

## Security scanning with Trivy
`make lint` runs `trivy config` on the Terraform code with the current environment's
values (`ENV=dev` by default). Trivy is pinned and checksum-verified in
`scripts/bootstrap.sh`: in March 2026 its releases 0.69.4 to 0.69.6 were hijacked
(CVE-2026-33634), a reminder that security tools are supply-chain targets too.
Findings the lab consciously accepts (egress for updates, no disk encryption on
Floci, no VPC Flow Logs) are listed in `.trivyignore.yaml`, each with a reason and
an expiry date. Fix the code rather than adding an entry.

## Going to production
Use the battle-tested [`devsec.hardening`](https://github.com/dev-sec/ansible-collection-hardening)
collection (`os_hardening`, `ssh_hardening`) and the CIS Benchmarks; test roles with
Molecule; run `make lint` + `terraform plan` in CI on every pull request; store state
remotely (`terraform/backend.tf.example`); give each human their own SSH key or, better,
short-lived SSH certificates.

## License
[MIT](LICENSE)
