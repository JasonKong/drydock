#!/usr/bin/env bash
# shellcheck disable=SC2154
# Creates the Entra ID app registration the console's Cloudflare Access login uses, in YOUR
# personal tenant (AZURE_CONFIG_DIR, never a work one), and writes its three values into .env.
# The client secret goes straight into .env and is never printed. Safe to run again: it reuses
# the app and rotates the secret.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${AZURE_CONFIG_DIR:=$HOME/.azure-personal}"
export AZURE_CONFIG_DIR
APP_NAME="${ENTRA_APP_NAME:-drydock-console}"

set -a
# shellcheck disable=SC1091,SC2154
. ./.env
set +a

# The Zero Trust team domain, for the redirect URI: https://<team>.cloudflareaccess.com
domain="${CF_TEAM_DOMAIN:-}"
if [ -z "$domain" ]; then
  domain=$(curl -fsS -m 30 -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
    "https://api.cloudflare.com/client/v4/accounts/$TF_VAR_account_id/access/organizations" |
    python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["auth_domain"])') || {
    echo "Could not read the Zero Trust team domain. Turn on Zero Trust (free) in the Cloudflare" >&2
    echo "dashboard and give the token Account > Access: Organizations, Identity Providers and Groups: Edit," >&2
    echo "or run again with CF_TEAM_DOMAIN=<team>.cloudflareaccess.com" >&2
    exit 1
  }
fi
redirect="https://${domain}/cdn-cgi/access/callback"
tenant=$(az account show --query tenantId -o tsv)
echo "Tenant ${tenant}, redirect ${redirect}"

app_id=$(az ad app list --display-name "$APP_NAME" --query "[0].appId" -o tsv)
if [ -z "$app_id" ]; then
  # Single tenant: only users of this directory (and guests you invite) can sign in.
  app_id=$(az ad app create --display-name "$APP_NAME" --sign-in-audience AzureADMyOrg \
    --web-redirect-uris "$redirect" --query appId -o tsv)
  echo "Created app ${APP_NAME}"
else
  az ad app update --id "$app_id" --web-redirect-uris "$redirect"
  echo "Reusing app ${APP_NAME}"
fi

# Microsoft Graph delegated: User.Read, openid, profile, email, offline_access.
graph=00000003-0000-0000-c000-000000000000
for p in e1fe6dd8-ba31-4d61-89e7-88639da4683d 37f7f235-527c-4136-accd-4a02d197296e \
  14dad69e-099b-42c9-810b-d002981feec1 64a6cdd6-aab1-4aaf-94b8-3cc8405e90d0 \
  7427e0e9-2fba-42fe-b0c0-848c9e6a8182; do
  az ad app permission add --id "$app_id" --api "$graph" --api-permissions "${p}=Scope" >/dev/null 2>&1 || true
done
az ad sp show --id "$app_id" >/dev/null 2>&1 || az ad sp create --id "$app_id" >/dev/null
# Consent for the whole tenant, so nobody sees a consent screen. Needs an admin; skip if refused.
az ad app permission admin-grant --id "$app_id" >/dev/null 2>&1 ||
  echo "Admin consent skipped: each user will see a one-time consent screen."

secret=$(az ad app credential reset --id "$app_id" --append --display-name "cloudflare-access" \
  --years 1 --query password -o tsv)

# Replace our three lines in .env, keeping everything else.
tmp=$(mktemp)
grep -v '^TF_VAR_entra_' .env >"$tmp" || true
[ -n "$(tail -c1 "$tmp")" ] && echo >>"$tmp"
{
  echo "TF_VAR_entra_client_id=${app_id}"
  echo "TF_VAR_entra_client_secret=${secret}"
  echo "TF_VAR_entra_tenant_id=${tenant}"
} >>"$tmp"
cat "$tmp" >.env && rm -f "$tmp"
echo "Wrote TF_VAR_entra_client_id, TF_VAR_entra_client_secret (not shown) and TF_VAR_entra_tenant_id to .env."
echo "Next: make cf-plan, then make cf-apply. The secret expires in 1 year; delete the app when you are done:"
echo "  az ad app delete --id ${app_id}"
