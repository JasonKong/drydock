variable "account_id" {
  type        = string
  description = "Cloudflare account id (shown on the right of the dashboard home)."
}

variable "zone_name" {
  type        = string
  description = "The domain that is already on Cloudflare, for example example.com."
}

variable "subdomain" {
  type        = string
  default     = "app"
  description = "The console is served at <subdomain>.<zone_name>."
}

variable "project_name" {
  type    = string
  default = "sr-agent-console"
}

variable "api_upstream" {
  type        = string
  default     = ""
  description = "Base URL of the agent API on Azure, for example https://ca-sragent-api.<env domain>. Empty until the API is deployed."
}

variable "sra_api_token" {
  type        = string
  sensitive   = true
  description = "The agent API's bearer token. The Pages Function adds it, so browsers never see it."
}

variable "access_emails" {
  type        = list(string)
  default     = []
  description = "If set, only these emails can open the console (Cloudflare Access, one-time PIN by email). Ignored when Entra is set. Empty with no Entra leaves the console open."
}

variable "entra_client_id" {
  type        = string
  default     = ""
  description = "Application (client) ID of the Entra app registration (scripts/setup-entra.sh). With the secret and tenant, the console signs in with Entra ID."
}

variable "entra_client_secret" {
  type        = string
  default     = ""
  sensitive   = true
  description = "Client secret of that Entra app registration."
}

variable "entra_tenant_id" {
  type        = string
  default     = ""
  description = "Directory (tenant) ID of the Entra tenant that holds the allowed users."
}

variable "access_session_duration" {
  type        = string
  default     = "24h"
  description = "How long a login lasts before Cloudflare Access asks again (30m to 730h)."
}

variable "enabled" {
  type        = bool
  default     = true
  description = "False takes the console offline: the custom domain and its DNS record are removed, the project stays. make web-off / make web-on flip it."
}
