# drydock

The Azure platform for [sr-agent](https://github.com/JasonKong/sr-agent), written as code: Bicep first, then the same slice again in Terraform. Sister of `slipway` (the AWS platform). Built to run a small public demo for as little money as possible.

## Target

| Part | Azure service | Cost stance |
| --- | --- | --- |
| Agent API, MCP server | Container Apps, scaled to zero | Free monthly grant |
| Database (Postgres + pgvector) | Postgres Flexible Server B1ms | 12 months free on a new account, then paid: stop or delete it after the demo |
| Images | GitHub Container Registry | Avoids Azure Container Registry, which has no free tier |
| Console | Cloudflare Pages, with a Function that adds the API token | Free |
| Guard rail | Subscription budget with email alerts | Deployed first |

## Layout

```
azure/main.bicep          subscription scope: resource group, budget, then the workload
azure/modules/            one module per concern
azure/main.bicepparam     values read from the environment (see .env.example)
cloudflare/               Terraform: Pages project, domain, DNS, optional Access, and the
                          Function that forwards /api to Azure and adds the API token
scripts/web-deploy.sh     builds sr-agent's console and uploads it to Pages
```

## Use

```bash
az login
cp .env.example .env     # set ALERT_EMAIL
make lint                # offline, free
make what-if             # read-only
make deploy              # asks you to confirm the what-if first
make destroy             # deletes the resource group
```

## Status

| Step | State |
| --- | --- |
| Budget and resource group | Deployed (dev, australiaeast) |
| Postgres Flexible Server with pgvector | Deployed (B1ms, Postgres 16) |
| Container Apps environment, file share, MCP server, API, setup job | Deployed and healthy; setup job has run (`az containerapp job start -g rg-sragent-dev -n caj-sragent-setup`) |
| Image `ghcr.io/jasonkong/sr-agent:demo` (private, amd64) | Pushed |
| Cloudflare Pages, DNS, proxy Function (Terraform in `cloudflare/`) | Written and validated; not applied |
| Terraform version of the Azure slice | Last |

## Console on and off

**Oracle or the real model.** The API starts in oracle mode: it answers from the simulator's answer key, so it needs no key and costs nothing, but only handles the seeded cases. For a live demo, run Ops `mode-live` with `live` typed in the confirm box: it hands the API your Anthropic key (the `ANTHROPIC_API_KEY` secret of the `ops` environment, set with `gh secret set ANTHROPIC_API_KEY --env ops`) and the Haiku model (about USD 0.0025 a diagnosis). `mode-oracle` takes both away again, and so does any Bicep deploy. Give that key its own monthly spend limit in the Anthropic console.

**Hours.** The demo is up on weekdays, 09:00 to 17:00 New Zealand time (daylight saving included); outside them the console still signs you in but the API is off. The apps follow a cron scale rule; the database follows two Logic Apps (`make schedule`, run once by someone who may assign roles: start 08:45 weekdays, stop 17:05 daily). To use it outside those hours, run Ops `db-start` then `apps-warm`, and `apps-sleep` then `db-stop` afterwards. Nothing switches live mode off by itself: run `mode-oracle` when you are done.

**Login.** Production sits behind Cloudflare Access with Microsoft Entra ID: opening the console redirects to a Microsoft sign-in, and only users of your own Entra tenant (plus guests you invite) get in; a login lasts 24 hours (`TF_VAR_access_session_duration`). One-time setup: turn on Zero Trust (free) in Cloudflare, give the API token Account > Access: Apps and Policies, Identity Providers and Groups, Organizations: Edit, then `make entra-setup` (creates the app in your personal tenant and writes three values into `.env`) and `make cf-apply`. Localhost (`docker compose`) has no login. Set `TF_VAR_access_emails` instead for a one-time PIN by email.

`make web-off` takes the console offline in seconds (removes its custom domain and DNS record; the Pages project stays). `make web-on` brings it back. Run `make db-stop` too when the demo is over, and `make destroy` when you are done with Azure.

## Pipelines

| Workflow | When | What |
| --- | --- | --- |
| `check.yml` | every pull request | Bicep build and lint, Terraform fmt and validate, ShellCheck, actionlint, secret scan. Offline, no secrets. |
| `ops.yml` | by hand | `status`, `apps-warm`, `apps-sleep`, `mode-live`, `mode-oracle`, `web-off`, `web-on`, `db-stop`, `db-start`. Runnable from a phone. |
| `deploy.yml` | by hand, after the `demo` reviewer approves | Bicep deploy with the chosen image tag, optional setup job, console upload, smoke test: the console must ask for a login, and the API must answer a search and a diagnosis. |

The image comes from the sr-agent repository, which publishes `ghcr.io/jasonkong/sr-agent:sha-xxxxxxx` from `main`. The package is public, so Azure pulls it without a credential.

One-time setup for `deploy.yml`:

```bash
make gh-oidc      # GitHub signs in to Azure with OIDC, only from this repo's `demo` environment
make gh-secrets   # copies the deploy secrets from .env to the `demo` environment, never printed
```

Cloudflare itself (Pages project, domain, DNS) is still applied by hand with `make cf-apply`: its Terraform state lives on your machine, and moving it to a remote backend is a separate step.

