# Optional: when access_emails is set, only those people can open the console. Cloudflare Access
# emails a one-time PIN, so no identity provider is needed. Free for up to 50 users.
resource "cloudflare_zero_trust_access_policy" "owner" {
  count      = length(var.access_emails) > 0 ? 1 : 0
  account_id = var.account_id
  name       = "${var.project_name}: allowed emails"
  decision   = "allow"
  include = [for e in var.access_emails : {
    email = { email = e }
  }]
}

resource "cloudflare_zero_trust_access_application" "console" {
  count            = length(var.access_emails) > 0 ? 1 : 0
  account_id       = var.account_id
  name             = var.project_name
  domain           = local.hostname
  type             = "self_hosted"
  session_duration = "24h"
  policies = [{
    id         = cloudflare_zero_trust_access_policy.owner[0].id
    precedence = 1
  }]
}
