// =============================================================
// PostgreSQL Flexible Server module (Assignment 8 state):
//   server + Entra (AAD) authentication + application database
//   + Azure-services firewall rule.
//
// Password auth is still Enabled here (expand phase).
// Exercise 1 flips passwordAuth to 'Disabled' and removes the
// administratorLogin* properties and the @secure param (contract).
// =============================================================

param location string
param serverName string
param databaseName string
param administratorLogin string

@secure()
@description('Admin password — unused by the app after the cutover; removed entirely in Exercise 1')
param administratorLoginPassword string

param tags object = {}

// --- PostgreSQL Flexible Server (Burstable B1ms — course standard) ---

resource postgresServer 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' = {
  name: serverName
  location: location
  sku: {
    name: 'Standard_B1ms'
    tier: 'Burstable'
  }
  properties: {
    version: '16'
    administratorLogin: administratorLogin
    administratorLoginPassword: administratorLoginPassword
    authConfig: {
      activeDirectoryAuth: 'Enabled' // tokens instead of passwords
      passwordAuth: 'Enabled' // both during the migration — Exercise 1 disables
      tenantId: subscription().tenantId
    }
    storage: {
      storageSizeGB: 32
    }
    backup: {
      backupRetentionDays: 7
      geoRedundantBackup: 'Disabled'
    }
    highAvailability: {
      mode: 'Disabled' // HA doubles the price — not for course projects
    }
  }
  tags: tags
}

// --- The application database ---

resource database 'Microsoft.DBforPostgreSQL/flexibleServers/databases@2024-08-01' = {
  parent: postgresServer
  name: databaseName
}

// --- Firewall: allow Azure services (the special 0.0.0.0 rule) ---

resource allowAzureServices 'Microsoft.DBforPostgreSQL/flexibleServers/firewallRules@2024-08-01' = {
  parent: postgresServer
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

output serverFqdn string = postgresServer.properties.fullyQualifiedDomainName
