data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

locals {
  hostname = "${var.subdomain}.${var.zone_name}"
}

# A Pages project without a git connection: the console build and its Function are uploaded
# with wrangler (make web-deploy), so the project is only a container plus its settings.
resource "cloudflare_pages_project" "console" {
  account_id        = var.account_id
  name              = var.project_name
  production_branch = "main"

  deployment_configs = {
    # The API wants fail_open equal in both environments; previews are not used here.
    preview = {
      compatibility_date = "2025-01-01"
      fail_open          = true
    }
    production = {
      compatibility_date = "2025-01-01"
      fail_open          = true
      env_vars = {
        API_UPSTREAM = {
          type  = "plain_text"
          value = var.api_upstream
        }
        # The Function refuses any other host, so the <project>.pages.dev address cannot be used
        # to reach the API around Cloudflare Access.
        ALLOWED_HOST = {
          type  = "plain_text"
          value = local.hostname
        }
        SRA_API_TOKEN = {
          type  = "secret_text"
          value = var.sra_api_token
        }
      }
    }
  }
}

resource "cloudflare_pages_domain" "console" {
  count        = var.enabled ? 1 : 0
  account_id   = var.account_id
  project_name = cloudflare_pages_project.console.name
  name         = local.hostname
}

resource "cloudflare_dns_record" "console" {
  count   = var.enabled ? 1 : 0
  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.hostname
  type    = "CNAME"
  content = "${cloudflare_pages_project.console.name}.pages.dev"
  proxied = true
  ttl     = 1
}
