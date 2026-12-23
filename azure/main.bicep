// drydock: the Azure platform for sr-agent. Deployed at subscription scope so it can create
// the resource group and the budget that guards it.
targetScope = 'subscription'

@description('Azure region for the resource group and everything in it.')
param location string = 'australiaeast'

@description('Short environment name, used in resource names.')
@allowed(['dev', 'demo'])
param environment string = 'dev'

@description('Monthly budget in the subscription currency. Alerts go to alertEmail.')
@minValue(1)
param budgetAmount int = 10

@description('Where budget alerts are sent.')
param alertEmail string

@description('Postgres administrator login.')
param pgAdminLogin string = 'sragent_admin'

@secure()
@description('Postgres administrator password. Never committed: read from the environment.')
param pgAdminPassword string

@description('First day of the month the budget starts in (must be the 1st). Pinned in the parameter file, so a redeploy never moves it.')
param budgetStart string

var tags = {
  project: 'drydock'
  environment: environment
}

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-sragent-${environment}'
  location: location
  tags: tags
}

module budget 'modules/budget.bicep' = {
  name: 'budget'
  params: {
    name: 'budget-drydock-${environment}'
    amount: budgetAmount
    contactEmails: [alertEmail]
    startDate: budgetStart
  }
}

module postgres 'modules/postgres.bicep' = {
  name: 'postgres'
  scope: rg
  params: {
    location: location
    tags: tags
    serverName: 'psql-sragent-${environment}-${uniqueString(rg.id)}'
    adminLogin: pgAdminLogin
    adminPassword: pgAdminPassword
  }
}

@description('Create the container apps and the setup job. Needs the image to exist, so it starts false.')
param deployApps bool = false

@description('The sr-agent Python image.')
param image string = 'ghcr.io/jasonkong/sr-agent:demo'

param registryUsername string = ''

@secure()
param registryPassword string = ''

@secure()
param mcpDbPassword string

@secure()
param auditDbPassword string

@secure()
param mcpHttpToken string

@secure()
param apiToken string

@secure()
param maskSalt string

@description('0 runs the API and the MCP server on weekday office hours only (New Zealand time); 1 keeps them up all the time.')
@minValue(0)
@maxValue(1)
param minReplicas int = 0

module apps 'modules/containerapps.bicep' = {
  name: 'containerapps'
  scope: rg
  params: {
    location: location
    tags: tags
    environmentName: 'cae-sragent-${environment}'
    storageAccountName: 'st${uniqueString(rg.id)}'
    deployApps: deployApps
    image: image
    registryUsername: registryUsername
    registryPassword: registryPassword
    dbHost: postgres.outputs.host
    dbAdminLogin: pgAdminLogin
    dbAdminPassword: pgAdminPassword
    mcpDbPassword: mcpDbPassword
    auditDbPassword: auditDbPassword
    mcpHttpToken: mcpHttpToken
    apiToken: apiToken
    maskSalt: maskSalt
    minReplicas: minReplicas
  }
}

output resourceGroupName string = rg.name
output budgetName string = budget.outputs.budgetName
output postgresHost string = postgres.outputs.host
output postgresServer string = postgres.outputs.serverName
output apiFqdn string = apps.outputs.apiFqdn
