# Loads .env if present; every target works with plain environment variables too.
-include .env
export

.PHONY: help lint build what-if deploy destroy

help: ## List targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

lint: ## Lint the Bicep (offline, free)
	az bicep lint --file azure/main.bicep

build: ## Compile Bicep to ARM JSON in a temp folder (offline, free)
	az bicep build --file azure/main.bicep --stdout >/dev/null && echo "ok"

what-if: ## Show what a deployment would change (read-only; needs az login)
	az deployment sub what-if --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam

deploy: ## Create the resource group and the budget (free; asks you to confirm)
	az deployment sub create --name drydock --location $(AZURE_LOCATION) \
	  --template-file azure/main.bicep --parameters azure/main.bicepparam --confirm-with-what-if

destroy: ## Delete the resource group and everything in it (asks you to confirm)
	az group delete --name rg-sragent-dev
