// A monthly cost budget for the whole subscription, with email alerts. It is the first thing
// deployed, before any resource that can cost money.
targetScope = 'subscription'

@description('Budget name.')
param name string

@description('Monthly amount, in the subscription currency.')
@minValue(1)
param amount int

@description('Who is emailed when a threshold is crossed.')
@minLength(1)
param contactEmails array

@description('First day of the month the budget starts in (budgets must start on the 1st).')
param startDate string

// Actual spend at 50, 80 and 100 per cent, and the forecast crossing 100 per cent.
var thresholds = [
  { key: 'actual50', threshold: 50, type: 'Actual' }
  { key: 'actual80', threshold: 80, type: 'Actual' }
  { key: 'actual100', threshold: 100, type: 'Actual' }
  { key: 'forecast100', threshold: 100, type: 'Forecasted' }
]

resource budget 'Microsoft.Consumption/budgets@2023-05-01' = {
  name: name
  properties: {
    category: 'Cost'
    amount: amount
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: startDate
    }
    notifications: toObject(thresholds, t => t.key, t => {
      enabled: true
      operator: 'GreaterThan'
      threshold: t.threshold
      thresholdType: t.type
      contactEmails: contactEmails
    })
  }
}

output budgetName string = budget.name
