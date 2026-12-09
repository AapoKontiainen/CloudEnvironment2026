// =============================================================
// Assignment 8 — Model solution: Campus Events environment
// (Assignment 6 main.bicep + managed identity, Entra-auth
//  PostgreSQL, Key Vault, passwordless connection string)
//
//   App Service Plan + Web App (system-assigned identity)
//   PostgreSQL Flexible Server, Entra auth enabled (module)
//   Storage account — accessed with managed identity (Exercise 2)
//   Key Vault + AdminApiKey reference (module)
//   Log Analytics + Application Insights (module)
//   Action Group + Http5xx alert (module)
// =============================================================

@description('Your name in lowercase, no special characters — used in resource names')
param yourName string

@description('Owner tag value AND alert notification address (school email)')
param ownerEmail string

@description('Environment name — part of every resource name')
param environment string = 'dev'

param location string = resourceGroup().location

@allowed(['F1', 'B1'])
@description('App Service Plan SKU. F1 = free, B1 = paid (scale-out capable)')
param appServiceSku string = 'F1'

@secure()
@description('PostgreSQL admin password — unused by the app; removed entirely in Exercise 1')
param postgresAdminPassword string

// --- Naming convention (course standard) and shared tags ---

var planName           = 'plan-cloud26-${yourName}-${environment}'
var appName            = 'app-cloud26-${yourName}-${environment}'
var postgresServerName = 'pg-cloud26-${yourName}-${environment}'
var databaseName       = 'campusevents'
var postgresAdminLogin = 'campusadmin'
var storageAccountName = 'stcloud26${yourName}${environment}' // storage names: no hyphens!
var logAnalyticsName   = 'log-cloud26-${yourName}-${environment}'
var appInsightsName    = 'appi-cloud26-${yourName}-${environment}'
var actionGroupName    = 'ag-cloud26-${yourName}-email'
var keyVaultName       = 'kv-cloud26-${yourName}-${environment}' // max 24 chars — keep yourName short

var tags = {
  Environment: environment
  Course: 'cloud26'
  Owner: ownerEmail
  ManagedBy: 'Bicep'
}

// --- PostgreSQL (module) ---

module postgres 'modules/postgres.bicep' = {
  name: 'postgresDeployment'
  params: {
    location: location
    serverName: postgresServerName
    databaseName: databaseName
    administratorLogin: postgresAdminLogin
    administratorLoginPassword: postgresAdminPassword
    tags: tags
  }
}

// --- Storage account (module) ---
// Exercise 2 replaced the key-based connection string with managed
// identity: the app gets only the (public) blob endpoint, and access
// comes from the Storage Blob Data Contributor role on the identity.
// No 'existing' + listKeys() needed anymore — the template got simpler.

module storage 'modules/storage.bicep' = {
  name: 'storageDeployment'
  params: {
    location: location
    storageAccountName: storageAccountName
    tags: tags
  }
}

// --- Key Vault (module) ---

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyVaultDeployment'
  params: {
    location: location
    keyVaultName: keyVaultName
    tags: tags
  }
}

// --- Monitoring (module) ---

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoringDeployment'
  params: {
    location: location
    logAnalyticsName: logAnalyticsName
    appInsightsName: appInsightsName
    tags: tags
  }
}

// --- App Service Plan ---

resource appServicePlan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: planName
  location: location
  sku: {
    name: appServiceSku
  }
  kind: 'linux'
  properties: {
    reserved: true // required flag for Linux plans
  }
  tags: tags
}

// --- Web App ---

resource webApp 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned' // the app's own identity — nothing to store, nothing to leak
  }
  properties: {
    serverFarmId: appServicePlan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'DOTNETCORE|10.0'
      alwaysOn: appServiceSku != 'F1' // F1 does not support Always On
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      appSettings: [
        {
          // Passwordless: authentication happens via the managed identity,
          // not via anything in this string. Username = the app's own name
          // (the database principal created with pgaadauth_create_principal).
          name: 'ConnectionStrings__DefaultConnection'
          value: 'Host=${postgres.outputs.serverFqdn};Database=${databaseName};Username=${appName};Ssl Mode=Require'
        }
        {
          // Not a secret: just the address. The BlobContainerClient uses
          // DefaultAzureCredential — access comes from the identity's
          // Storage Blob Data Contributor role, not from a key.
          name: 'Storage__BlobEndpoint'
          value: storage.outputs.blobEndpoint
        }
        {
          // A pointer, not a value: App Service fetches the secret with the
          // managed identity. Trailing '/' (no version) = always the latest.
          name: 'AdminApiKey'
          value: '@Microsoft.KeyVault(SecretUri=${keyVault.outputs.vaultUri}secrets/AdminApiKey/)'
        }
        {
          name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
          value: monitoring.outputs.connectionString
        }
      ]
    }
  }
}

// --- Alerts (module) ---

module alerts 'modules/alerts.bicep' = {
  name: 'alertsDeployment'
  params: {
    alertEmail: ownerEmail
    webAppId: webApp.id
    actionGroupName: actionGroupName
    tags: tags
  }
}

// --- Outputs (read by scripts and pipelines) ---

output webAppUrl string = 'https://${webApp.properties.defaultHostName}'
output webAppPrincipalId string = webApp.identity.principalId
output postgresServerFqdn string = postgres.outputs.serverFqdn
output keyVaultName string = keyVaultName
