# =============================================================================
# Makefile - the single entry point of the lab. Run `make` to list targets.
# -----------------------------------------------------------------------------
# Every command used during the demo is here, so nobody has to remember flags.
# ENV selects the environment (Terraform workspace + tfvars + Ansible inventory).
#   make tf-apply ENV=staging
# =============================================================================
SHELL := /bin/bash
.DEFAULT_GOAL := help

ENV    ?= dev
# Where `make expose` publishes the demo site (one address of this machine, never 0.0.0.0).
EXPOSE_ADDR ?= 127.0.0.1
EXPOSE_PORT ?= 80
TAGS   ?= all
HOST   ?= web-01
# Hosts/groups to install Docker on with `make docker` (overrides docker_enabled for them).
# Empty = follow docker_enabled from group_vars/ (off everywhere by default).
DOCKER_LIMIT ?=

ROOT      := $(CURDIR)
VENV      := $(ROOT)/.venv/bin
TF        := terraform -chdir=terraform
TFVARS    := envs/$(ENV).tfvars
INVENTORY := inventories/$(ENV)/hosts.yml
# Ansible always runs from ansible/ so that ansible.cfg is picked up.
DOCKER_ARGS = $(if $(DOCKER_LIMIT),--limit $(DOCKER_LIMIT) -e docker_enabled=true)
ANSIBLE   := cd ansible && PATH="$(VENV):$$PATH" ANSIBLE_CONFIG=ansible.cfg
PLAYBOOK  := $(ANSIBLE) $(VENV)/ansible-playbook -i $(INVENTORY)

export AWS_ENDPOINT_URL      := http://localhost:4566
export AWS_ACCESS_KEY_ID     := test
export AWS_SECRET_ACCESS_KEY := test
export AWS_DEFAULT_REGION    := us-east-1

##@ Setup
.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage: make \033[36m<target>\033[0m [ENV=dev|staging]\n"} \
	  /^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2 } \
	  /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) }' $(MAKEFILE_LIST)

.PHONY: bootstrap
bootstrap: ## Install Terraform, Ansible, linters, build the lab VM image
	./scripts/bootstrap.sh

.PHONY: doctor
doctor: ## Check that every prerequisite is in place
	./scripts/doctor.sh

##@ Floci (local AWS)
.PHONY: up
up: ## Start Floci (AWS emulator) on localhost:4566
	docker compose up -d --wait
	@echo "Floci is up -> API http://localhost:4566 | console http://localhost:4566/_floci/ui"

.PHONY: down
down: ## Stop Floci (instances stay as containers until destroyed)
	docker compose down

##@ Terraform (provisioning)
.PHONY: tf-init
tf-init: ## terraform init + select the ENV workspace
	$(TF) init -input=false
	$(TF) workspace select -or-create $(ENV)

.PHONY: tf-plan
tf-plan: tf-init ## Show what Terraform WOULD change (read this before applying!)
	$(TF) fmt -check -recursive
	$(TF) validate
	$(TF) plan -input=false -var-file=$(TFVARS) -out=$(ENV).tfplan

.PHONY: tf-apply
tf-apply: tf-plan ## Apply the reviewed plan, then generate the Ansible inventory
	$(TF) apply -input=false $(ENV).tfplan
	@rm -f terraform/$(ENV).tfplan
	@$(MAKE) --no-print-directory inventory ENV=$(ENV)

.PHONY: tf-output
tf-output: ## Show Terraform outputs of ENV
	$(TF) workspace select $(ENV) && $(TF) output

.PHONY: inventory
inventory: ## (Re)generate ansible/inventories/ENV/hosts.yml from Terraform outputs, wait for SSH
	python3 scripts/gen_inventory.py $(ENV)
	./scripts/wait-for-ssh.sh $(ENV)

##@ Ansible (configuration & hardening)
.PHONY: audit
audit: ## Security snapshot seen from the outside (run before AND after hardening)
	./scripts/audit.sh $(ENV)

.PHONY: harden-check
harden-check: ## Dry run: what WOULD the hardening change? (--check --diff)
	$(PLAYBOOK) harden.yml --check --diff --tags $(TAGS)

.PHONY: harden
harden: ## Apply the Zero Trust hardening (TAGS=users,ssh,os,firewall,detection)
	$(PLAYBOOK) harden.yml --tags $(TAGS)

.PHONY: deploy
deploy: ## Deploy the demo app (nginx proxy -> token-protected API)
	$(PLAYBOOK) deploy.yml

.PHONY: docker-check
docker-check: ## Dry run of the Docker role (make docker-check DOCKER_LIMIT=app)
	$(PLAYBOOK) deploy.yml --tags docker --check --diff $(DOCKER_ARGS)

.PHONY: docker
docker: ## Install hardened Docker Engine (make docker DOCKER_LIMIT=app, or docker_enabled in group_vars)
	$(PLAYBOOK) deploy.yml --tags docker $(DOCKER_ARGS)

.PHONY: verify
verify: ## Assert every security claim (SSH, accounts, files, network, app)
	$(PLAYBOOK) verify.yml

.PHONY: site
site: ## harden + deploy + verify in one go
	$(PLAYBOOK) site.yml

.PHONY: probe
probe: ## Probe the network from a foreign container (what an attacker in the network sees)
	./scripts/probe.sh $(ENV)

.PHONY: expose
expose: ## Publish web-01:80 on EXPOSE_ADDR:EXPOSE_PORT (make expose EXPOSE_ADDR=192.168.1.50)
	./scripts/expose.sh $(ENV) $(EXPOSE_ADDR) $(EXPOSE_PORT)

.PHONY: unexpose
unexpose: ## Stop publishing the demo site
	./scripts/expose.sh $(ENV) $(EXPOSE_ADDR) $(EXPOSE_PORT) --stop

.PHONY: ssh
ssh: ## SSH into HOST as the admin account (make ssh HOST=app-01)
	./scripts/lab-ssh.sh $(ENV) $(HOST)

##@ Quality
.PHONY: lint
lint: ## Lint everything: terraform fmt/validate, tflint, trivy, yamllint, ansible-lint, gitleaks
	$(TF) fmt -check -recursive
	$(TF) validate
	cd terraform && tflint --recursive
	@# Security scan of the Terraform code with this env's values. Accepted risks
	@# (each with a reason and an expiry date) live in .trivyignore.yaml.
	trivy config --quiet --exit-code 1 --severity MEDIUM,HIGH,CRITICAL \
	  --ignorefile .trivyignore.yaml --tf-vars terraform/$(TFVARS) terraform
	$(VENV)/yamllint -s ansible
	$(ANSIBLE) $(VENV)/ansible-lint --offline
	gitleaks dir . --no-banner --redact --config .gitleaks.toml

##@ Teardown
.PHONY: destroy
destroy: tf-init ## Destroy every resource of ENV (instances, network, secrets)
	@# The LAN forwarder would point to an instance that no longer exists.
	./scripts/expose.sh $(ENV) $(EXPOSE_ADDR) $(EXPOSE_PORT) --stop
	$(TF) destroy -input=false -auto-approve -var-file=$(TFVARS)
	rm -rf .secrets/$(ENV) ansible/inventories/$(ENV)/hosts.yml
	@# Same ports will be reused with NEW host keys: forget the old ones.
	rm -f .secrets/known_hosts

.PHONY: reset
reset: ## EMERGENCY: wipe Floci, every lab container/network and all local state
	./scripts/reset.sh

.PHONY: clean
clean: ## Destroy dev AND staging, stop Floci
	-$(MAKE) --no-print-directory destroy ENV=dev
	-$(MAKE) --no-print-directory destroy ENV=staging
	docker compose down -v
