# Loads .env if present; every target works with plain environment variables too.
-include .env
export

# drydock uses its own Azure CLI login, so it never touches another account signed in on this
# machine. Run `AZURE_CONFIG_DIR=$(AZURE_CONFIG_DIR) az login` once.
AZURE_CONFIG_DIR ?= $(HOME)/.azure-personal
export AZURE_CONFIG_DIR

AZURE_LOCATION ?= australiaeast
export AZURE_LOCATION

.PHONY: help account lint build what-if deploy destroy

help: ## List targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

account: ## Show the Azure account and subscription every deployment would use
	@az account show --query '{subscription:name, id:id, user:user.name}' -o table \
	  || (echo "Not signed in: AZURE_CONFIG_DIR=$(AZURE_CONFIG_DIR) az login" >&2; exit 1)

lint: ## Lint the Bicep (offline, free)
	az bicep lint --file azure/main.bicep

build: ## Compile Bicep to ARM JSON in a temp folder (offline, free)
	az bicep build --file azure/main.bicep --stdout >/dev/null && echo "ok"

what-if: account ## Show what a deployment would change (read-only; needs az login)
	az deployment sub what-if --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam

deploy: account ## Create the resource group and the budget (free; asks you to confirm)
	az deployment sub create --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam --confirm-with-what-if

destroy: account ## Delete the resource group and everything in it (asks you to confirm)
	az group delete --name rg-sragent-dev
