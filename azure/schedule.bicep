// Starts and stops the Postgres server on New Zealand office hours, with two small Logic Apps.
// Deployed by hand (`make schedule`), not by the Deploy workflow: it assigns a role, which the
// GitHub identity (Contributor) is not allowed to do. The apps' own hours are a scale rule in
// modules/containerapps.bicep.
targetScope = 'resourceGroup'

param location string = resourceGroup().location
param serverName string

// Windows time zone id: covers both NZST and NZDT, so daylight saving needs no edit.
var timeZone = 'New Zealand Standard Time'
var contributor = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b24988ac-6180-42a0-ab88-20f7382dd24c')

resource server 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' existing = {
  name: serverName
}

var jobs = [
  // Before the apps wake at 09:00, so the database is ready for them.
  { name: 'logic-sragent-db-start', action: 'start', days: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'], hour: '8', minute: 45 }
  // Every day, so a manual start at a weekend (or Azure's own restart after 7 days) is undone too.
  { name: 'logic-sragent-db-stop', action: 'stop', days: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'], hour: '17', minute: 5 }
]

resource workflows 'Microsoft.Logic/workflows@2019-05-01' = [for job in jobs: {
  name: job.name
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    state: 'Enabled'
    definition: {
      '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
      contentVersion: '1.0.0.0'
      triggers: {
        schedule: {
          type: 'Recurrence'
          recurrence: {
            frequency: 'Week'
            interval: 1
            timeZone: timeZone
            schedule: { weekDays: job.days, hours: [job.hour], minutes: [job.minute] }
          }
        }
      }
      actions: {
        database: {
          type: 'Http'
          inputs: {
            method: 'POST'
            uri: '${environment().resourceManager}${substring(server.id, 1)}/${job.action}?api-version=2024-08-01'
            authentication: { type: 'ManagedServiceIdentity', audience: environment().resourceManager }
          }
          runAfter: {}
        }
      }
    }
  }
}]

// Each Logic App may act on this one server and nothing else.
resource grants 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for (job, i) in jobs: {
  name: guid(server.id, job.name, contributor)
  scope: server
  properties: {
    roleDefinitionId: contributor
    principalId: workflows[i].identity.principalId
    principalType: 'ServicePrincipal'
  }
}]
