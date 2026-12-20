#!/usr/bin/env bash
# One-off: let this repository's `demo` environment sign in to Azure without a stored password
# (OpenID Connect). Run it signed in to the personal Azure account (see the Makefile's account
# target). It creates an app registration, trusts only <repo>'s demo and ops environments, and gives it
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

# GitHub presents the owner and repository by id, not by name (repo:OWNER@ID/REPO@ID:...), so
# a deleted and re-created repository of the same name cannot reuse the trust.
OWNER_ID="$(gh api "repos/${REPO}" --jq .owner.id)"
REPO_ID="$(gh api "repos/${REPO}" --jq .id)"
OWNER="${REPO%%/*}"
NAME="${REPO##*/}"

# `demo` deploys (after the reviewer approves); `ops` runs the switches and the nightly guard.
for env in "$ENVIRONMENT" ops; do
  SUBJECT="repo:${OWNER}@${OWNER_ID}/${NAME}@${REPO_ID}:environment:${env}"
  if [ -z "$(az ad app federated-credential list --id "$APP_ID" --query "[?subject=='${SUBJECT}'].name | [0]" -o tsv)" ]; then
    az ad app federated-credential create --id "$APP_ID" --parameters "{
      \"name\": \"github-${env}-id\",
      \"issuer\": \"https://token.actions.githubusercontent.com\",
      \"subject\": \"${SUBJECT}\",
      \"audiences\": [\"api://AzureADTokenExchange\"]
    }" > /dev/null
  fi
done

az role assignment create --assignee "$APP_ID" --role Contributor --scope "/subscriptions/${SUB}" > /dev/null 2>&1 || true

# These three are identifiers, not secrets.
gh variable set AZURE_CLIENT_ID --repo "$REPO" --body "$APP_ID"
gh variable set AZURE_TENANT_ID --repo "$REPO" --body "$TENANT"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$SUB"
echo "done: ${REPO} can sign in to subscription ${SUB} from its '${ENVIRONMENT}' and 'ops' environments only"
