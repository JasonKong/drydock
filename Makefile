# Loads .env if present; every target works with plain environment variables too.
-include .env
export

# drydock uses its own Azure CLI login, so it never touches another account signed in on this
# machine. Run `AZURE_CONFIG_DIR=$(AZURE_CONFIG_DIR) az login` once.
AZURE_CONFIG_DIR ?= $(HOME)/.azure-personal
export AZURE_CONFIG_DIR

AZURE_LOCATION ?= australiaeast
export AZURE_LOCATION

.PHONY: help secrets guard db-stop db-start account lint build what-if deploy destroy schedule

help: ## List targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

SECRET_NAMES = PG_ADMIN_PASSWORD MCP_DB_PASSWORD AUDIT_DB_PASSWORD MCP_HTTP_TOKEN SRA_API_TOKEN MCP_MASK_SALT

secrets: ## Add generated passwords and tokens to .env for any that are missing (never printed)
	@touch .env
	@for n in $(SECRET_NAMES); do \
	  grep -q "^$$n=." .env || { printf '%s=%s\n' "$$n" "$$(openssl rand -hex 24)" >> .env; echo "added $$n to .env"; }; \
	done

guard:
	@for n in $(SECRET_NAMES); do \
	  [ -n "$$(printenv $$n)" ] || { echo "$$n is empty: run make secrets, then make again" >&2; exit 1; }; \
	done

account: ## Show the Azure account and subscription every deployment would use
	@az account show --query '{subscription:name, id:id, user:user.name}' -o table \
	  || (echo "Not signed in: AZURE_CONFIG_DIR=$(AZURE_CONFIG_DIR) az login" >&2; exit 1)

lint: ## Lint the Bicep (offline, free)
	az bicep lint --file azure/main.bicep

build: ## Compile Bicep to ARM JSON in a temp folder (offline, free)
	az bicep build --file azure/main.bicep --stdout >/dev/null && echo "ok"

what-if: account guard ## Show what a deployment would change (read-only; needs az login)
	az deployment sub what-if --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam

deploy: account guard ## Create the resource group and the budget (free; asks you to confirm)
	az deployment sub create --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam --confirm-with-what-if

PG_SERVER = $$(az postgres flexible-server list -g rg-sragent-dev --query '[0].name' -o tsv)

db-stop: account ## Stop the Postgres server: no compute charge while stopped (storage still billed)
	az postgres flexible-server stop -g rg-sragent-dev -n $(PG_SERVER)

db-start: account ## Start the Postgres server again (Azure restarts it by itself after 7 days)
	az postgres flexible-server start -g rg-sragent-dev -n $(PG_SERVER)

schedule: account ## Database office hours (weekdays 08:45 to 17:05 NZ time) as two Logic Apps
	az deployment group create -g rg-sragent-dev --name schedule --template-file azure/schedule.bicep \
	  --parameters serverName=$(PG_SERVER) --query properties.provisioningState -o tsv

destroy: account ## Delete the resource group and everything in it (asks you to confirm)
	az group delete --name rg-sragent-dev

# Cloudflare (Terraform runs in Docker, so nothing to install). Needs CLOUDFLARE_API_TOKEN,
# CLOUDFLARE_ACCOUNT_ID, TF_VAR_account_id and TF_VAR_zone_name in .env; see .env.example.
export TF_VAR_sra_api_token = $(SRA_API_TOKEN)
TF = docker run --rm -i -v "$(CURDIR)/cloudflare":/work -w /work \
  -e CLOUDFLARE_API_TOKEN -e TF_VAR_account_id -e TF_VAR_zone_name -e TF_VAR_subdomain \
  -e TF_VAR_api_upstream -e TF_VAR_access_emails -e TF_VAR_entra_client_id -e TF_VAR_entra_client_secret \
  -e TF_VAR_entra_tenant_id -e TF_VAR_access_session_duration -e TF_VAR_sra_api_token -e TF_VAR_enabled hashicorp/terraform:1.17

.PHONY: cf-fmt cf-validate cf-plan cf-apply entra-setup web-deploy web-off web-on gh-oidc gh-secrets

entra-setup: ## Create the Entra app for the console login in your personal tenant; writes .env
	AZURE_CONFIG_DIR=$(AZURE_CONFIG_DIR) ./scripts/setup-entra.sh

cf-fmt: ## Format the Terraform (offline)
	$(TF) fmt

cf-validate: ## Validate the Terraform (offline, free)
	$(TF) init -backend=false -input=false >/dev/null && $(TF) validate

cf-plan: ## Show what Terraform would change in Cloudflare (read-only)
	$(TF) init -input=false >/dev/null && $(TF) plan

cf-apply: ## Create or update the Cloudflare project, domain and DNS (asks you to confirm)
	$(TF) init -input=false >/dev/null && $(TF) apply

web-deploy: ## Build the console and upload it with its proxy Function to Cloudflare Pages
	CLOUDFLARE_ACCOUNT_ID=$(TF_VAR_account_id) scripts/web-deploy.sh

web-off: ## Take the console offline now (removes its domain and DNS record; no prompt)
	$(TF) init -input=false >/dev/null && TF_VAR_enabled=false $(TF) apply -auto-approve

web-on: ## Bring the console back online (no prompt)
	$(TF) init -input=false >/dev/null && TF_VAR_enabled=true $(TF) apply -auto-approve

gh-oidc: ## One-off: let GitHub Actions sign in to Azure without a password (asks first)
	scripts/setup-github-oidc.sh

gh-secrets: ## Copy the deploy secrets from .env to the GitHub `demo` environment (never printed)
	scripts/gh-secrets.sh
