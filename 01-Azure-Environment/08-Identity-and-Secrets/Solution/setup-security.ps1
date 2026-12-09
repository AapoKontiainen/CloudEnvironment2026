# =============================================================
# Model solution — Guided section C: the access session.
# Run AFTER the expand PR (identity + Entra auth + vault) has
# deployed. Everything here is access-granting, which the
# pipeline's Contributor role deliberately cannot do — you,
# the subscription Owner, run this once.
#
# The database principal + grants (Steps 6-7) are NOT here:
# they run inside psql — see grants.sql next to this script.
# =============================================================

# --- Edit these ---
$YourName = "matti"                       # same value as in dev.bicepparam
$Environment = "dev"

# --- Derived names (course convention) ---
$RG      = "rg-cloud26-$YourName-$Environment"
$Server  = "pg-cloud26-$YourName-$Environment"
$App     = "app-cloud26-$YourName-$Environment"
$Vault   = "kv-cloud26-$YourName-$Environment"
$Storage = "stcloud26$YourName$Environment"   # storage names: no hyphens!

# --- Who am I? ---
$Upn = az ad signed-in-user show --query userPrincipalName --output tsv
$Oid = az ad signed-in-user show --query id --output tsv
Write-Host "Signed in as: $Upn"
# Several tenants on this machine? These two answer from your DEFAULT subscription's tenant.
# Make sure it is the tenant of the subscription you deploy to: az account show --query user.name

# --- Step 5: make me the PostgreSQL Entra admin ---
az postgres flexible-server microsoft-entra-admin create `
  --resource-group $RG `
  --server-name $Server `
  --display-name $Upn `
  --object-id $Oid `
  --type User

# --- Step 8: Key Vault roles — smallest role, smallest scope ---
$KvId = az keyvault show --name $Vault --query id --output tsv

# The app may READ secrets (and nothing else)
$AppPrincipal = az webapp identity show `
  --resource-group $RG `
  --name $App `
  --query principalId --output tsv

# --assignee-object-id + --assignee-principal-type: no directory lookup needed (a fresh managed
# identity is not always findable yet, and multi-tenant CLIs look in the wrong place)
az role assignment create `
  --assignee-object-id $AppPrincipal --assignee-principal-type ServicePrincipal `
  --role "Key Vault Secrets User" --scope $KvId

# I may WRITE secrets (to set the value below)
az role assignment create `
  --assignee-object-id $Oid --assignee-principal-type User `
  --role "Key Vault Secrets Officer" --scope $KvId

# --- Exercise 2: keyless Blob Storage — data-plane roles ---
# Owner manages the account but cannot read a single blob without
# a DATA-plane role; the app and I both get the smallest one that
# covers upload + read, scoped to this account only.
$StorageId = az storage account show `
  --resource-group $RG `
  --name $Storage `
  --query id --output tsv

az role assignment create `
  --assignee-object-id $AppPrincipal `
  --assignee-principal-type ServicePrincipal `
  --role "Storage Blob Data Contributor" `
  --scope $StorageId

az role assignment create `
  --assignee-object-id $Oid --assignee-principal-type User `
  --role "Storage Blob Data Contributor" --scope $StorageId

# --- Step 9: the one secret that must exist ---
$ApiKey = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')

az keyvault secret set `
  --vault-name $Vault `
  --name AdminApiKey `
  --value $ApiKey `
  --output none

Write-Host ""
Write-Host "AdminApiKey stored in Key Vault '$Vault'."
Write-Host "Client value for testing (do not commit anywhere): $ApiKey"
Write-Host ""
Write-Host "Next: connect to Postgres with a token and run grants.sql —"
Write-Host "  `$env:PGPASSWORD = az account get-access-token --resource-type oss-rdbms --query accessToken --output tsv"
Write-Host "  docker run --rm -it -e PGPASSWORD postgres:16 psql `"host=$Server.postgres.database.azure.com dbname=postgres user=$Upn sslmode=require`""
