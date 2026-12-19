// Postgres 16 on the cheapest Flexible Server size (Burstable B1ms), with the pgvector
// extension allowed. Public endpoint with TLS and a password: no private networking, which
// would need a VNet and cost more. Fine for a demo of simulated data; not for real data.
param location string
param tags object

@description('Server name; globally unique because it is part of the host name.')
param serverName string

@description('Administrator login.')
param adminLogin string

@secure()
@description('Administrator password.')
param adminPassword string

@description('Database created for the application.')
param databaseName string = 'sr_agent'

resource server 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' = {
  name: serverName
  location: location
  tags: tags
  sku: {
    name: 'Standard_B1ms'
    tier: 'Burstable'
  }
  properties: {
    version: '16'
    administratorLogin: adminLogin
    administratorLoginPassword: adminPassword
    authConfig: {
      activeDirectoryAuth: 'Disabled'
      passwordAuth: 'Enabled'
    }
    storage: {
      storageSizeGB: 32
      autoGrow: 'Disabled'
    }
    // Backups cannot be switched off on a Flexible Server. 7 days is the minimum, and backup
    // storage up to the size of the server's storage is included in the price.
    backup: {
      backupRetentionDays: 7
      geoRedundantBackup: 'Disabled'
    }
    highAvailability: {
      mode: 'Disabled'
    }
    network: {
      publicNetworkAccess: 'Enabled'
    }
  }
}

// pgvector must be allow-listed before `CREATE EXTENSION vector` works.
resource extensions 'Microsoft.DBforPostgreSQL/flexibleServers/configurations@2024-08-01' = {
  parent: server
  name: 'azure.extensions'
  properties: {
    value: 'VECTOR'
    source: 'user-override'
  }
}

resource database 'Microsoft.DBforPostgreSQL/flexibleServers/databases@2024-08-01' = {
  parent: server
  name: databaseName
  properties: {
    charset: 'UTF8'
    collation: 'en_US.utf8'
  }
  dependsOn: [extensions]
}

// 0.0.0.0 is Azure's marker for "other Azure services" (Container Apps will connect from there).
resource allowAzure 'Microsoft.DBforPostgreSQL/flexibleServers/firewallRules@2024-08-01' = {
  parent: server
  name: 'AllowAllAzureServicesAndResourcesWithinAzureIps'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
  dependsOn: [database]
}

output host string = server.properties.fullyQualifiedDomainName
output databaseName string = database.name
output serverName string = server.name
