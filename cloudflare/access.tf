# The console's login. Two ways, chosen by variables:
#   - Entra ID (production): set entra_client_id, entra_client_secret and entra_tenant_id
#     (scripts/setup-entra.sh creates the app). Anyone who can sign in to that tenant gets in,
#     so the tenant is the allow list: invite a guest to let someone else watch.
#   - One-time PIN by email: set access_emails instead. No identity provider needed.
# With neither set the console is open. Localhost (docker compose) never goes through Access.
locals {
  use_entra = var.entra_client_id != "" && var.entra_client_secret != "" && var.entra_tenant_id != ""
  use_pin   = !local.use_entra && length(var.access_emails) > 0
  gated     = local.use_entra || local.use_pin
}

resource "cloudflare_zero_trust_access_identity_provider" "entra" {
  count      = local.use_entra ? 1 : 0
  account_id = var.account_id
  name       = "${var.project_name}: Microsoft Entra ID"
  type       = "azureAD"
  config = {
    client_id     = var.entra_client_id
    client_secret = var.entra_client_secret
    directory_id  = var.entra_tenant_id
  }
}

resource "cloudflare_zero_trust_access_policy" "owner" {
  count      = local.gated ? 1 : 0
  account_id = var.account_id
  name       = local.use_entra ? "${var.project_name}: signed in with Entra ID" : "${var.project_name}: allowed emails"
  decision   = "allow"
  include = local.use_entra ? [{
    login_method = { id = cloudflare_zero_trust_access_identity_provider.entra[0].id }
    }] : [for e in var.access_emails : {
    email = { email = e }
  }]
}

resource "cloudflare_zero_trust_access_application" "console" {
  count                     = local.gated ? 1 : 0
  account_id                = var.account_id
  name                      = var.project_name
  domain                    = local.hostname
  type                      = "self_hosted"
  session_duration          = var.access_session_duration
  allowed_idps              = local.use_entra ? [cloudflare_zero_trust_access_identity_provider.entra[0].id] : null
  auto_redirect_to_identity = local.use_entra
  policies = [{
    id         = cloudflare_zero_trust_access_policy.owner[0].id
    precedence = 1
  }]
}
