#!/usr/bin/env bash
# One-off: let this repository's `demo` environment sign in to Azure without a stored password
# (OpenID Connect). Run it signed in to the personal Azure account (see the Makefile's account
# target). It creates an app registration, trusts only <repo>:environment:demo, and gives it
# Contributor on the subscription, which a subscription-scope Bicep deployment needs.
set -euo pipefail

REPO="${REPO:-JasonKong/drydock}"
ENVIRONMENT="${ENVIRONMENT:-demo}"
export AZURE_CONFIG_DIR="${AZURE_CONFIG_DIR:-$HOME/.azure-personal}"

az account show --query '{subscription:name, id:id, user:user.name}' -o table
read -r -p "Create the GitHub deploy identity in this subscription? (y/n) " answer
[ "$answer" = "y" ] || { echo "cancelled"; exit 1; }

SUB="$(az account show --query id -o tsv)"
TENANT="$(az account show --query tenantId -o tsv)"

APP_ID="$(az ad app list --display-name drydock-github --query '[0].appId' -o tsv)"
if [ -z "$APP_ID" ]; then
  APP_ID="$(az ad app create --display-name drydock-github --query appId -o tsv)"
fi
az ad sp show --id "$APP_ID" > /dev/null 2>&1 || az ad sp create --id "$APP_ID" > /dev/null

SUBJECT="repo:${REPO}:environment:${ENVIRONMENT}"
if [ -z "$(az ad app federated-credential list --id "$APP_ID" --query "[?subject=='${SUBJECT}'].name | [0]" -o tsv)" ]; then
  az ad app federated-credential create --id "$APP_ID" --parameters "{
    \"name\": \"github-${ENVIRONMENT}\",
    \"issuer\": \"https://token.actions.githubusercontent.com\",
    \"subject\": \"${SUBJECT}\",
    \"audiences\": [\"api://AzureADTokenExchange\"]
  }" > /dev/null
fi

az role assignment create --assignee "$APP_ID" --role Contributor --scope "/subscriptions/${SUB}" > /dev/null 2>&1 || true

# These three are identifiers, not secrets.
gh variable set AZURE_CLIENT_ID --repo "$REPO" --body "$APP_ID"
gh variable set AZURE_TENANT_ID --repo "$REPO" --body "$TENANT"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$SUB"
echo "done: ${REPO} can deploy to subscription ${SUB} from its '${ENVIRONMENT}' environment only"
