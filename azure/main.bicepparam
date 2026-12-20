using 'main.bicep'

// Values come from the environment (see .env.example), so no address or amount is committed.
param alertEmail = readEnvironmentVariable('ALERT_EMAIL')
param location = readEnvironmentVariable('AZURE_LOCATION', 'australiaeast')
param budgetAmount = int(readEnvironmentVariable('BUDGET_AMOUNT', '10'))
param pgAdminPassword = readEnvironmentVariable('PG_ADMIN_PASSWORD')
param budgetStart = '2026-12-01'
param deployApps = readEnvironmentVariable('DEPLOY_APPS', 'false') == 'true'
param image = readEnvironmentVariable('SRAGENT_IMAGE', 'ghcr.io/jasonkong/sr-agent:demo')
param registryUsername = readEnvironmentVariable('GHCR_USERNAME', '')
param registryPassword = readEnvironmentVariable('GHCR_TOKEN', '')
param mcpDbPassword = readEnvironmentVariable('MCP_DB_PASSWORD')
param auditDbPassword = readEnvironmentVariable('AUDIT_DB_PASSWORD')
param mcpHttpToken = readEnvironmentVariable('MCP_HTTP_TOKEN')
param apiToken = readEnvironmentVariable('SRA_API_TOKEN')
param maskSalt = readEnvironmentVariable('MCP_MASK_SALT')
param minReplicas = int(readEnvironmentVariable('MIN_REPLICAS', '1'))
