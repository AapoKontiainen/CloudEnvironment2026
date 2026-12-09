param serverName string
param principalId string
param principalName string

@allowed([
  'ServicePrincipal'
  'User'
  'Group'
])
param principalType string

param tenantId string

resource postgresServer 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' existing = {
  name: serverName
}

resource administrator 'Microsoft.DBforPostgreSQL/flexibleServers/administrators@2024-08-01' = {
  parent: postgresServer
  name: principalId
  properties: {
    principalName: principalName
    principalType: principalType
    tenantId: tenantId
  }
}
