// =============================================================
// Key Vault module: the place for secrets that must exist.
//
// Deliberately NOT here: the secret VALUES. A value in the
// template would end up in version control, deployment logs,
// and what-if output. Bicep ships the pointer; a human ships
// the value once:  az keyvault secret set ...
//
// Also not here: role assignments. The pipeline's Contributor
// role cannot grant access (by design) — the subscription Owner
// grants the app's identity "Key Vault Secrets User" via CLI.
// =============================================================

param location string
param keyVaultName string
param tags object = {}

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: keyVaultName
  location: location
  tags: tags
  properties: {
    sku: {
      family: 'A'
      name: 'standard' // Premium adds HSM-backed keys — not needed here
    }
    tenantId: subscription().tenantId
    enableRbacAuthorization: true // RBAC, not legacy access policies
    enableSoftDelete: true
    softDeleteRetentionInDays: 7 // deleted vault reserves its name this long (az keyvault purge releases)
  }
}

output vaultUri string = keyVault.properties.vaultUri
