output "console_url" {
  value = "https://${local.hostname}"
}

output "pages_project" {
  value = cloudflare_pages_project.console.name
}
