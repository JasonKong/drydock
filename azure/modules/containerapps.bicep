// The Container Apps environment, the file share that carries sr-agent's generated data, and
// (when deployApps is true) the MCP server, the agent API and the one-off setup job.
//
// Everything scales to zero, so an idle demo uses none of the free monthly grant. The first
// request after idle waits for a cold start: the API wakes, then wakes the MCP server.
param location string
param tags object

param environmentName string
param storageAccountName string

@description('false creates only the environment and storage; true also creates the apps, which need the image to exist.')
param deployApps bool

@description('The sr-agent Python image, for example ghcr.io/<owner>/sr-agent:<tag>.')
param image string

@description('Registry login. Leave both empty when the image is public.')
param registryUsername string = ''

@secure()
param registryPassword string = ''

param dbHost string
param dbName string = 'sr_agent'
param dbAdminLogin string

@secure()
param dbAdminPassword string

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

// The apps run on New Zealand office hours (scale rule below) and are at zero otherwise. 1 keeps
// them running around the clock (Ops apps-warm does the same without a deploy).
@minValue(0)
@maxValue(1)
param minReplicas int = 0

// Weekdays 09:00 to 17:00, New Zealand time (daylight saving included). With only this rule, a
// request outside those hours does not wake the app: it is off, not merely cold.
var officeHours = [
  {
    name: 'office-hours'
    custom: {
      type: 'cron'
      metadata: { timezone: 'Pacific/Auckland', start: '0 9 * * 1-5', end: '0 17 * * 1-5', desiredReplicas: '1' }
    }
  }
]

// Same uid as the image's non-root user, so the app can write to the share.
var shareMountOptions = 'uid=10001,gid=10001,dir_mode=0770,file_mode=0660'
var dbSuffix = '@${dbHost}:5432/${dbName}?sslmode=require'
var adminUrl = 'postgresql://${dbAdminLogin}:${dbAdminPassword}${dbSuffix}'
var readerUrl = 'postgresql://sr_mcp:${mcpDbPassword}${dbSuffix}'
var auditUrl = 'postgresql://sr_audit:${auditDbPassword}${dbSuffix}'

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  properties: {
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
  }
}

resource files 'Microsoft.Storage/storageAccounts/fileServices@2023-05-01' = {
  parent: storage
  name: 'default'
}

// sr-agent's var/ folder: simulator logs (read by the MCP server) and the answer key (read by
// the oracle). The setup job writes it; the apps read it.
resource share 'Microsoft.Storage/storageAccounts/fileServices/shares@2023-05-01' = {
  parent: files
  name: 'srvar'
  properties: {
    shareQuota: 1
  }
}

resource env 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: environmentName
  location: location
  tags: tags
  properties: {
    // No Log Analytics workspace: it is one more resource to pay for. The log stream still
    // works (az containerapp logs show --follow).
    zoneRedundant: false
  }
}

resource envStorage 'Microsoft.App/managedEnvironments/storages@2024-03-01' = {
  parent: env
  name: 'srvar'
  properties: {
    azureFile: {
      accountName: storage.name
      accountKey: storage.listKeys().keys[0].value
      shareName: share.name
      accessMode: 'ReadWrite'
    }
  }
}

var registries = empty(registryPassword) ? [] : [
  {
    server: split(image, '/')[0]
    username: registryUsername
    passwordSecretRef: 'registry-password'
  }
]
var registrySecrets = empty(registryPassword) ? [] : [
  { name: 'registry-password', value: registryPassword }
]

var volumes = [
  {
    name: 'srvar'
    storageType: 'AzureFile'
    storageName: envStorage.name
    mountOptions: shareMountOptions
  }
]
var volumeMounts = [
  { volumeName: 'srvar', mountPath: '/app/var' }
]

resource mcp 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'ca-sragent-mcp'
  location: location
  tags: tags
  properties: {
    managedEnvironmentId: env.id
    configuration: {
      activeRevisionsMode: 'Single'
      // Internal only: just the API calls it.
      ingress: { external: false, targetPort: 8765, transport: 'http', allowInsecure: false }
      registries: registries
      secrets: concat(registrySecrets, [
        { name: 'mcp-database-url', value: readerUrl }
        { name: 'mcp-http-token', value: mcpHttpToken }
        { name: 'mcp-mask-salt', value: maskSalt }
      ])
    }
    template: {
      containers: [
        {
          name: 'mcp'
          image: image
          command: ['sr-mcp', '--transport', 'http', '--host', '0.0.0.0']
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: [
            { name: 'MCP_DATABASE_URL', secretRef: 'mcp-database-url' }
            { name: 'MCP_HTTP_TOKEN', secretRef: 'mcp-http-token' }
            { name: 'MCP_MASK_SALT', secretRef: 'mcp-mask-salt' }
          ]
          volumeMounts: volumeMounts
        }
      ]
      volumes: volumes
      scale: { minReplicas: minReplicas, maxReplicas: 1, rules: officeHours }
    }
  }
  dependsOn: [setupJob]
}

resource api 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: 'ca-sragent-api'
  location: location
  tags: tags
  properties: {
    managedEnvironmentId: env.id
    configuration: {
      activeRevisionsMode: 'Single'
      // The only public entry point. Every route but /healthz needs the bearer token.
      ingress: { external: true, targetPort: 8766, transport: 'http', allowInsecure: false }
      registries: registries
      secrets: concat(registrySecrets, [
        { name: 'audit-database-url', value: auditUrl }
        { name: 'mcp-http-token', value: mcpHttpToken }
        { name: 'api-token', value: apiToken }
      ])
    }
    template: {
      containers: [
        {
          name: 'api'
          image: image
          // Oracle mode answers from the simulator's answer key: no model key, no model cost.
          command: ['entrypoint-api.sh']
          resources: { cpu: json('0.25'), memory: '0.5Gi' }
          env: [
            { name: 'SR_API_MODE', value: 'oracle' }
            // If live is ever switched on, use Haiku: the agent's own default is Opus.
            { name: 'SRA_MODEL', value: 'claude-haiku-5-5' }
            { name: 'SRA_MCP_URL', value: 'https://${mcp!.properties.configuration.ingress.fqdn}/mcp' }
            { name: 'SRA_AUDIT_DATABASE_URL', secretRef: 'audit-database-url' }
            { name: 'MCP_HTTP_TOKEN', secretRef: 'mcp-http-token' }
            { name: 'SRA_API_TOKEN', secretRef: 'api-token' }
          ]
          volumeMounts: volumeMounts
        }
      ]
      volumes: volumes
      scale: { minReplicas: minReplicas, maxReplicas: 1, rules: officeHours }
    }
  }
}

// Run once after a deployment (and again to re-seed): az containerapp job start.
resource setupJob 'Microsoft.App/jobs@2024-03-01' = if (deployApps) {
  name: 'caj-sragent-setup'
  location: location
  tags: tags
  properties: {
    environmentId: env.id
    configuration: {
      triggerType: 'Manual'
      replicaTimeout: 1800
      replicaRetryLimit: 0
      manualTriggerConfig: { parallelism: 1, replicaCompletionCount: 1 }
      registries: registries
      secrets: concat(registrySecrets, [
        { name: 'database-url', value: adminUrl }
        { name: 'mcp-database-url', value: readerUrl }
        { name: 'audit-database-url', value: auditUrl }
        { name: 'mask-salt', value: maskSalt }
      ])
    }
    template: {
      containers: [
        {
          name: 'setup'
          image: image
          command: ['init.sh']
          resources: { cpu: json('1'), memory: '2Gi' }
          env: [
            { name: 'DATABASE_URL', secretRef: 'database-url' }
            { name: 'MCP_DATABASE_URL', secretRef: 'mcp-database-url' }
            { name: 'SRA_AUDIT_DATABASE_URL', secretRef: 'audit-database-url' }
            { name: 'MCP_MASK_SALT', secretRef: 'mask-salt' }
          ]
          volumeMounts: volumeMounts
        }
      ]
      volumes: volumes
    }
  }
}

output environmentName string = env.name
output apiFqdn string = deployApps ? api!.properties.configuration.ingress.fqdn : ''
