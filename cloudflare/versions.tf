terraform {
  required_version = ">= 1.10"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

# The API token comes from the CLOUDFLARE_API_TOKEN environment variable, never from a file.
provider "cloudflare" {}
