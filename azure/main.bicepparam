using 'main.bicep'

// Values come from the environment (see .env.example), so no address or amount is committed.
param alertEmail = readEnvironmentVariable('ALERT_EMAIL')
param location = readEnvironmentVariable('AZURE_LOCATION', 'australiaeast')
param budgetAmount = int(readEnvironmentVariable('BUDGET_AMOUNT', '10'))
param pgAdminPassword = readEnvironmentVariable('PG_ADMIN_PASSWORD')
param budgetStart = '2026-12-01'
