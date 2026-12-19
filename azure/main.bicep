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

@description('First day of the current month; budgets must start on the 1st.')
param budgetStart string = utcNow('yyyy-MM-01')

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

output resourceGroupName string = rg.name
output budgetName string = budget.outputs.budgetName
