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

`make web-off` takes the console offline in seconds (removes its custom domain and DNS record; the Pages project stays). `make web-on` brings it back. Run `make db-stop` too when the demo is over, and `make destroy` when you are done with Azure.
