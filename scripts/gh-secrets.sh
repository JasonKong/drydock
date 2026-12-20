#!/usr/bin/env bash
# Copy the values the deploy workflow needs from .env into the repository's `demo` environment
# as secrets. Values are streamed to GitHub over stdin and never printed.
set -euo pipefail

REPO="${REPO:-JasonKong/drydock}"
ENVIRONMENT="${ENVIRONMENT:-demo}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$HERE/.env" ] || { echo ".env not found" >&2; exit 1; }

for name in ALERT_EMAIL PG_ADMIN_PASSWORD MCP_DB_PASSWORD AUDIT_DB_PASSWORD MCP_HTTP_TOKEN \
            SRA_API_TOKEN MCP_MASK_SALT CLOUDFLARE_API_TOKEN; do
  value="$(grep -m1 "^${name}=" "$HERE/.env" | cut -d= -f2-)"
  [ -n "$value" ] || { echo "$name is empty in .env" >&2; exit 1; }
  printf '%s' "$value" | gh secret set "$name" --repo "$REPO" --env "$ENVIRONMENT"
done
# The ops environment only needs the Cloudflare token (to switch the console's DNS record).
grep -m1 '^CLOUDFLARE_API_TOKEN=.' "$HERE/.env" | cut -d= -f2- | tr -d '\n' \
  | gh secret set CLOUDFLARE_API_TOKEN --repo "$REPO" --env ops
echo "done: 8 secrets set on ${REPO} (environment ${ENVIRONMENT})"
