#!/usr/bin/env bash
# Build sr-agent's console and upload it, with the proxy Function, to Cloudflare Pages.
# Needs Docker (Node 22 runs in a container; the host's Node is not used),
# CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID in the environment.
set -euo pipefail

SR_AGENT_DIR="${SR_AGENT_DIR:-$(cd "$(dirname "$0")/../../sr-agent" && pwd)}"
PROJECT="${PAGES_PROJECT:-sr-agent-console}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
: "${CLOUDFLARE_API_TOKEN:?set CLOUDFLARE_API_TOKEN}"
: "${CLOUDFLARE_ACCOUNT_ID:?set CLOUDFLARE_ACCOUNT_ID}"
[ -f "$SR_AGENT_DIR/packages/web/package.json" ] || { echo "sr-agent console not found in $SR_AGENT_DIR" >&2; exit 1; }

echo "Building the console (Node 22 in Docker, from a clean copy of the source)..."
# Build in a copy without node_modules or dist: the host's node_modules hold macOS binaries that
# the Linux container cannot use, and the build must not write into the sr-agent checkout.
BUILD="$(mktemp -d)"
rsync -a --exclude node_modules --exclude dist "$SR_AGENT_DIR/packages/web/" "$BUILD/"
docker run --rm -v "$BUILD":/web -w /web node:22-alpine \
  sh -c "corepack enable && pnpm install --frozen-lockfile && pnpm build"

# wrangler looks for functions/ next to the folder it uploads.
STAGE="$(mktemp -d)"
cp -R "$BUILD/dist" "$STAGE/dist"
cp -R "$HERE/cloudflare/functions" "$STAGE/functions"

echo "Uploading to Cloudflare Pages project $PROJECT..."
docker run --rm -e CLOUDFLARE_API_TOKEN -e CLOUDFLARE_ACCOUNT_ID -v "$STAGE":/stage -w /stage \
  node:22-alpine npx --yes wrangler@4 pages deploy dist --project-name "$PROJECT" --branch main
