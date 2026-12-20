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
  description = "If set, only these emails can open the console (Cloudflare Access, one-time PIN by email). Empty leaves it open."
}

variable "enabled" {
  type        = bool
  default     = true
  description = "False takes the console offline: the custom domain and its DNS record are removed, the project stays. make web-off / make web-on flip it."
}
