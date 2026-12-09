# Assignment 8: Identity and secrets — killing the last password

Welcome to the eighth assignment! Assignment 5 removed passwords from your *pipeline* with OIDC. But look closely at your environment: the app still logs into PostgreSQL **with a password**, that password lives in GitHub as `PG_PASSWORD`, and your admin API endpoints are **wide open to the whole internet** — anyone who finds your URL can delete every event. This assignment closes all three gaps with the same idea the pipeline already uses: **identity instead of secrets**. The app gets a **Managed Identity** and connects to PostgreSQL passwordless; the one secret that must exist (an API key) moves into **Key Vault**; and you finish by auditing **who can do what** in your resource group with RBAC eyes.

The exercise proceeds **step by step**: the secret inventory, an additive infrastructure PR, an access-granting CLI session, the cutover PR, proof, and an RBAC audit. Type everything **yourself** — every step is explained: what it does and why.

> **Note:** This assignment continues the Assignment 5–7 way of working: every infra and code change goes through your **pipeline** — branch, PR, gates, merge, auto-deploy. The database must be **running** throughout (mind your Assignment 7 schedule).

> **Cost note:** Key Vault Standard costs fractions of a cent per 10 000 operations — effectively free at course scale. Everything else in this assignment is configuration, not new compute.

The pictures in this assignment come from the course staff's test run (names `ture08`, region France Central). Yours will show your own names — the *shape* of each screen is what matters. Secrets in the pictures are masked; yours will not be, so think before you screenshot.

---

## Additional material

<details>
<summary><strong>Show section</strong></summary>

**Theory materials** (Finnish, with an English version linked at the top of the page where one exists):
- [Azure Managed Identity](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md)) - Identity instead of secrets, DefaultAzureCredential, RBAC — **read this first**
- [Azure Key Vault](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md)) - Secrets, RBAC roles, Key Vault references
- [Azure Database for PostgreSQL](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#microsoft-entra--autentikointi--yhteys-ilman-salasanaa) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#microsoft-entra-authentication--connecting-without-a-password)) - Entra authentication: admin, principal, GRANTs, token
- [Azure Blob Storage — access control](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Blob-Storage.md#pääsynhallinta-avaimet-sas-ja-entra-id) *(Finnish)* - Keys, SAS and Entra ID (Exercise 2)
- [HTTP status codes — 401 vs 403](https://github.com/xamk-mire/Xamk-wiki/blob/main/C%23/fin/04-Advanced/WebAPI/HTTP-Reference.md#401-vs-403--yleinen-sekaannus) *(Finnish)* - The two "no" answers the locked door gives
- [Secrets management overview](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/Secrets-Management/README.md) *(Finnish)* - What counts as a secret and where it may live
- [CI/CD](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md)) - OIDC — the same idea you now apply to the database

**External links:**
- [Managed identities overview](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)
- [Entra authentication for PostgreSQL Flexible Server](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-azure-ad-authentication)
- [Key Vault references in App Service](https://learn.microsoft.com/en-us/azure/app-service/app-service-key-vault-references)
- [Azure RBAC overview](https://learn.microsoft.com/en-us/azure/role-based-access-control/overview) and [role assignments](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-assignments) - Principal + role + scope
- [Microsoft Entra ID fundamentals](https://learn.microsoft.com/en-us/entra/fundamentals/whatis) - Tenants, users, service principals
- [Key Vault RBAC guide](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide) - Data-plane roles and why Owner is not enough
- [Minimal API endpoint filters](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/minimal-apis/min-api-filters) - The mechanism behind `RequireApiKey`
- [Threat modeling (Microsoft SDL)](https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats) and [OWASP threat modeling](https://owasp.org/www-community/Threat_Modeling) - STRIDE, the checklist Exercise 4 borrows

</details>

---

## What do you need?

<details>
<summary><strong>Show section</strong></summary>

- The full environment from [Assignment 7](../07-Cost-Management/README.md), pipeline green, **database running**
- Azure CLI signed in — and note: on your student subscription **you are Owner**, which matters in section C
- Docker running (for `psql` — same image as Assignment 3)
- The course variables, set once per terminal — the snippets below use them instead of `<your-name>` everywhere:

```powershell
$YourName      = "<your-name>"
$ResourceGroup = "rg-cloud26-$YourName-dev"
$AppName       = "app-cloud26-$YourName-dev"
$PgServer      = "pg-cloud26-$YourName-dev"
$VaultName     = "kv-cloud26-$YourName-dev"
```

</details>

---

## What are we building?

<details>
<summary><strong>Show section</strong></summary>

```
   BEFORE                                   AFTER
  ┌─────────────────────────────┐          ┌─────────────────────────────┐
  │ App ──"Password=Xyz…"──► DB │          │ App ──(managed identity,    │
  │        ▲                    │          │        1 h token)───────► DB │
  │        └── PG_PASSWORD      │          │                             │
  │            in GitHub        │          │ AdminApiKey lives in        │
  │                             │          │ KEY VAULT; app reads it     │
  │ DELETE /api/events/{id}     │          │ via a Key Vault reference   │
  │   → 204 for ANYONE 😱      │          │                             │
  └─────────────────────────────┘          │ DELETE /api/events/{id}     │
                                           │   → 401 without X-Api-Key   │
                                           └─────────────────────────────┘
```

**Target state at the end of the assignment:**

1. The web app has a **system-assigned managed identity**, created in Bicep
2. The app connects to PostgreSQL **without any password** — Entra tokens, refreshed automatically
3. Admin operations (create/update/delete events) require an **API key**; the key's only home is **Key Vault**, and the app reads it through a **Key Vault reference**
4. You can read an **RBAC role assignment list** and explain every row — including why the pipeline *cannot* grant roles
5. (Exercise 1) Password authentication is disabled entirely and `PG_PASSWORD` is deleted — **zero real secrets left in GitHub**
6. (Exercise 2) Blob Storage access is **keyless** too — the storage account key leaves the configuration the same way the password did

</details>

---

## What do you return?

<details>
<summary><strong>Show section</strong></summary>

**All returns go to the Learn platform.** Submit only screenshots plus one short answers document — no code, no Bicep, no workflow files. Collect the items as you go; the same list is repeated under *Submission* at the end.

- [ ] Screenshot: the expand PR's what-if — identity + authConfig modifications, vault creation, nothing deleted (Step 4)
- [ ] Screenshot: `psql` connected with a token — the prompt after Step 6, no password used
- [ ] Screenshot: the `pgaadauth_create_principal` result and your GRANT statements (Step 7)
- [ ] Screenshot: app settings list with the **passwordless connection string** visible (Step 15)
- [ ] Screenshot: the green Key Vault reference in Environment variables (Step 15)
- [ ] **Link:** your app's `/health` URL — Healthy over an identity-authenticated database connection
- [ ] Screenshot: the 401 / 201 / 204 trio from the locked-door demo (Step 16)
- [ ] In your answers document: the RBAC table with every row explained + your least-privilege verdict on the pipeline (Step 17)
- [ ] Screenshot: exercise 1 — the what-if for `passwordAuth: 'Disabled'` and the empty-ish GitHub secrets page afterwards
- [ ] Screenshot: exercise 2 — a poster uploading and rendering with **no `AccountKey=` in the app settings list** (show the list)
- [ ] Screenshot: exercise 3 — the new tests green in CI
- [ ] In your answers document: exercise 4 — the threat model with your verdicts per finding

Theory questions in [questions.md](questions.md) are **not** submitted — they are exam training (try first, then [example-answers.md](example-answers.md)).

</details>

---

# Guided section

## Guided section A — The secret inventory

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

You cannot eliminate what you have not counted. Security work starts with an honest inventory, so take five minutes and fill this in for your own environment:

| # | Secret / weakness | Where it lives | Blast radius if leaked |
|---|-------------------|----------------|-------------------------|
| 1 | PostgreSQL admin password | GitHub secret `PG_PASSWORD` → Bicep param → connection string in App Service settings | Full read/write/drop on all data |
| 2 | Storage account key | `listKeys()` in Bicep → `ConnectionStrings__Storage` in App Service settings | Full read/write/delete on every blob — and the key never expires |
| 3 | Admin API is open | (not a secret — the *absence* of one) | Anyone deletes/creates events |
| 4 | ...anything else you find? | `az webapp config appsettings list` is a good place to look | |

**The hierarchy you are climbing** — each level strictly better than the one below:

```
Level 0: secret hardcoded in source            (never — you have never done this)
Level 1: secret in config file in the repo     (never)
Level 2: secret in an env var / GitHub secret  ← PG_PASSWORD and the storage key are here
Level 3: secret in Key Vault, read by identity ← AdminApiKey goes here
Level 4: NO secret — the connection itself     ← the DB connection goes here
         is identity-based                        (and storage, in Exercise 2)
```

**Why is Level 4 better than a well-stored password?** A password is long-lived: leaked once, it works until someone notices and rotates it. A managed identity's token lives ~1 hour, is never stored anywhere, and is issued only to the running app. You already trusted this exact argument in Assignment 5 when OIDC replaced deployment credentials — today the *application* gets the same upgrade the *pipeline* got.

### Where configuration lives: App Service environment variables

Before touching anything, be precise about *where* rows 1 and 2 of the inventory physically are. Every **application setting** of an App Service is an **environment variable** of your app's process — nothing more exotic. ASP.NET Core reads environment variables into `IConfiguration` at startup, and a double underscore in the name becomes a colon in the configuration path: `ConnectionStrings__DefaultConnection` is what `GetConnectionString("DefaultConnection")` returns. Bicep's `appSettings` list, the Portal's **Environment variables** blade and this CLI command are three views of the same list:

```powershell
az webapp config appsettings list `
  --resource-group $ResourceGroup --name $AppName `
  --query "[].{name:name, value:value}" --output table
```

![az webapp config appsettings list before the cutover: ConnectionStrings__DefaultConnection with Username=campusadmin and a Password, ConnectionStrings__Storage with an AccountKey, and the App Insights connection string](images/cli-appsettings-before.png)

This is the "before" picture of the whole assignment: two long-lived secrets sitting in plain text in environment variables, readable by anyone with Reader-level access to the app's configuration. Keep the output — Step 15 takes the same picture again, and the difference is your result.

Two consequences follow from "they are just environment variables". First, a Key Vault reference (Step 12) is still an app setting: App Service resolves the `@Microsoft.KeyVault(...)` marker *before* your process starts and injects the plain value, so your code reads configuration exactly as it always has. Second, a setting that holds a secret is only as safe as the list it sits in — which is why the goal is not to hide the list but to make its contents harmless.

**The vocabulary, one line each** — the terms the rest of this assignment uses without stopping; every one is explained again at the step where you first use it:

| Term | One line | Depth |
|------|----------|-------|
| **Microsoft Entra ID / tenant** | Azure's identity directory (formerly Azure AD); a tenant is one directory with its own `tenantId` | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#sanasto-entra-id-tenant-service-principal-ja-tunnisteet) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#vocabulary-entra-id-tenant-service-principal-and-the-identifiers)) |
| **Service principal / managed identity** | An application's account in the tenant; a managed identity is one whose secret Azure keeps for you | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#mikä-on-managed-identity) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#what-is-a-managed-identity)) |
| **objectId / principalId vs. clientId** | The object a role is granted to vs. the id an app signs in with — different GUIDs | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#sanasto-entra-id-tenant-service-principal-ja-tunnisteet) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#vocabulary-entra-id-tenant-service-principal-and-the-identifiers)) |
| **UPN** | A user's sign-in name (`firstname.lastname@edu.xamk.fi`); guests look like `name_domain.com#EXT#@…` | same |
| **RBAC / role assignment** | Role-based access control: *who* + *which role* + *on which scope*; scope inherits downwards | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes)) |
| **Control plane vs. data plane** | Managing a resource vs. touching its contents — Owner has the first, not the second | same |
| **Least privilege** | The smallest role that works, on the narrowest scope | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolit-key-vault--käyttöön) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#roles-for-using-key-vault)) |
| **Entra admin, database principal, GRANT** | The server-level admin who creates roles; the app's role; the DML rights it gets | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#entra-admin-tietokantaprincipal-ja-grantit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#the-entra-admin-the-database-principal-and-the-grants)) |
| **Token (audience, lifetime)** | A signed, ~1-hour proof issued to the running app; one audience per service | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#token-pohjainen-autentikointi) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#token-based-authentication)) |
| **DefaultAzureCredential** | One credential class: managed identity in Azure, your `az login` locally | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#mitä-defaultazurecredential-tekee) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#what-does-defaultazurecredential-do)) |
| **Key Vault: secret, version, soft delete** | A named, versioned value; deleted things stay recoverable and the name stays reserved | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#nimi-versio-ja-soft-delete) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#name-version-and-soft-delete)) |
| **Secrets User vs. Secrets Officer** | Read values vs. read and write them — the app gets the first, you the second | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#key-vault-rbac--roolit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#key-vault-rbac-roles)) |
| **Key Vault reference** | An app setting whose value App Service fetches from the vault with the app's identity | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#key-vault--referenssit-app-servicessä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#key-vault-references-in-app-service)) |
| **Expand–contract** | Add the new alongside the old, switch, then remove the old — three safe PRs | [wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#expand-contract-riskialtis-muutos-kahdessa-prssä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#expand-contract-a-risky-change-in-two-prs)) |
| **401 vs. 403** | "Who are you?" vs. "I know who you are and the answer is no" | [HTTP reference](https://github.com/xamk-mire/Xamk-wiki/blob/main/C%23/fin/04-Advanced/WebAPI/HTTP-Reference.md#401-vs-403--yleinen-sekaannus) *(fi)* |

</details>

---

## Guided section B — The additive PR: identity, Entra auth, Key Vault

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

Everything in this PR is **additive** — new capabilities, zero behavior change. The app keeps using its password; nothing can break. The pattern has a name, **expand–contract**: first *expand* (add the new path next to the old — this PR), then *cut over* (section D), then *contract* (remove the old path — Exercise 1). Each PR is safe on its own, and each can be reverted alone. [wiki: expand–contract](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#expand-contract-riskialtis-muutos-kahdessa-prssä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#expand-contract-a-risky-change-in-two-prs))

### Step 1: Give the web app an identity

On a new branch, in `infra/main.bicep`, add an `identity` block to the web app resource (same level as `properties`):

```bicep
resource webApp 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    // ... everything you already have stays unchanged ...
```

And a new output at the bottom of the file:

```bicep
output webAppPrincipalId string = webApp.identity.principalId
```

**What did this buy?** Azure creates an identity in **Microsoft Entra ID** — Azure's identity directory, formerly Azure AD — whose lifecycle is welded to this web app: born with it, deleted with it, impossible to leak because there is nothing to copy — no password, no certificate, no key. Technically it is a **service principal** (an application's account in your tenant) whose credential Azure holds for you; the `principalId` the Bicep outputs is its **objectId**, the GUID every role assignment in section C is bound to. System-assigned (vs. user-assigned) is right here because exactly one app needs it.

📖 **Theory:** [what a managed identity is](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#mikä-on-managed-identity) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#what-is-a-managed-identity)) · [Entra ID, tenant, service principal, the GUIDs](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#sanasto-entra-id-tenant-service-principal-ja-tunnisteet) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#vocabulary-entra-id-tenant-service-principal-and-the-identifiers)) · [system- vs. user-assigned](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#system-assigned-vs-user-assigned) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#system-assigned-vs-user-assigned))

### Step 2: Teach PostgreSQL to speak Entra

**Entra authentication** means the database accepts a short-lived Entra token in place of a password, for any identity in your **tenant** — your user account, the app's managed identity. The server has to know *which* tenant to trust, hence `tenantId: subscription().tenantId`: the directory your subscription belongs to. Both authentication methods can be on at once, which is what makes this PR additive.

📖 **Theory:** [Entra authentication for PostgreSQL](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#microsoft-entra--autentikointi--yhteys-ilman-salasanaa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#microsoft-entra-authentication--connecting-without-a-password)) · [Entra auth for Flexible Server](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-azure-ad-authentication)

In `infra/modules/postgres.bicep`, add an `authConfig` block into the server's `properties`:

```bicep
  properties: {
    version: '16'
    administratorLogin: administratorLogin
    administratorLoginPassword: administratorLoginPassword
    authConfig: {
      activeDirectoryAuth: 'Enabled'
      passwordAuth: 'Enabled' // both, for now — the cutover comes later
      tenantId: subscription().tenantId
    }
    // ... storage, backup, highAvailability unchanged ...
```

**Why keep `passwordAuth: 'Enabled'`?** The app still authenticates with the password until section D. Flipping both sides in one deploy would mean an outage if anything in between is misconfigured. Expand now, contract later — Exercise 1 finishes the job.

### Step 3: The Key Vault module

A **Key Vault** is a small, audited store for secrets, keys and certificates, reached over HTTPS at `https://<name>.vault.azure.net/` — so the name is globally unique and limited to 3–24 characters. Two settings in the module below matter for the rest of the assignment: `enableRbacAuthorization: true` makes access a matter of **RBAC roles** (the same model as everywhere else in Azure, instead of the vault's legacy access policies), and **soft delete** keeps deleted secrets and vaults recoverable — and keeps the vault's *name* reserved until it is recovered or purged.

📖 **Theory:** [what Key Vault is](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#mikä-on-key-vault) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#what-is-key-vault)) · [RBAC vs. access policies](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#permission-model-rbac-vs-access-policy) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#permission-model-rbac-vs-access-policy)) · [name, version, soft delete](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#nimi-versio-ja-soft-delete) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#name-version-and-soft-delete))

Create `infra/modules/keyvault.bicep`:

```bicep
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
    softDeleteRetentionInDays: 7 // deleted vaults/secrets are recoverable this long
  }
}

output vaultUri string = keyVault.properties.vaultUri
```

Note what is **not** here: the secret itself. **Secret values do not belong in IaC** — the template would put them in version control, deployment logs, and what-if output. Bicep creates the *place*; a human (or a rotation process) puts the *value* in exactly once, in section C.

Wire it into `main.bicep` — a name variable and the module call:

```bicep
var keyVaultName = 'kv-cloud26-${yourName}-${environment}'
```

```bicep
// --- Key Vault (module) ---

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyVaultDeployment'
  params: {
    location: location
    keyVaultName: keyVaultName
    tags: tags
  }
}
```

> **Reminder — Key Vault names:** globally unique, 3–24 characters, letters/digits/hyphens. `kv-cloud26-<your-name>-dev` fits only if your name is short — count the characters and shorten your name part if needed. Also: soft delete means a deleted vault **reserves its name** for 7 days (`az keyvault purge` releases it) — worth knowing before your next resurrection test.

### Step 4: Ship the expand

**First, one thing the pipeline cannot do.** Key Vault is a new resource *type* in your subscription, and — exactly as with Log Analytics in Assignment 6 — the pipeline's Contributor identity is not allowed to register a resource provider. Register it once yourself, as Owner, before the PR deploys; otherwise the deploy fails with `MissingSubscriptionRegistration` for `Microsoft.KeyVault`:

```powershell
az provider register --namespace Microsoft.KeyVault --wait
az provider show --namespace Microsoft.KeyVault --query registrationState --output tsv
# → Registered
```

![az provider register Microsoft.KeyVault, then registrationState Registered — and the MissingSubscriptionRegistration error the pipeline would otherwise stop at](images/cli-provider-register-keyvault.png)

Then ship:

```powershell
git add infra/
git commit -m "Add managed identity, Entra auth on PostgreSQL, and Key Vault (additive)"
git push -u origin identity-and-vault
```

PR → the what-if check should show: web app **modified**, postgres **modified** (authConfig), vault **created**, nothing deleted. Read it, react to the AI review, merge, watch the deploy — and confirm the app still works exactly as before (`/health` → Healthy). Expand complete, nothing broke.

![What-if of the expand PR: + Microsoft.KeyVault/vaults/kv-cloud26-ture08-dev, ~ flexibleServers with authConfig.activeDirectoryAuth Disabled => Enabled and + tenantId, ~ sites/app-cloud26-ture08-dev, the usual = Nochange and * Ignore lines — 1 to create, 5 to modify, 7 no change, 6 to ignore](images/actions-log-what-if-expand.png)

Two things in the staff run's what-if are worth knowing before you read yours. The PostgreSQL change is explicit — `activeDirectoryAuth: "Disabled" => "Enabled"` plus the new `tenantId` — but the web app's `~ Modify` **does not mention the identity block at all**; what-if lists only its usual `siteConfig` noise. The identity is still created (Step 8 reads its principal id), so do not take the silence as a missing change — what-if predicts property diffs, and the `identity` object is not one it diffs well. And the `* Ignore` list has grown again: the Assignment 7 processing rule, the availability test and its alert, the pipeline's identity — everything that exists but is not in your template.

</details>

---

## Guided section C — The access session: who may do what

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

Identities and vaults now exist, but nobody may *do* anything yet. This section grants exactly four permissions — each one deliberately, each one the smallest that works. Notably, this is the one section your pipeline **cannot** do for you, and understanding why is half the lesson: your pipeline's service principal is a **Contributor** — it can create and modify resources, but **granting access is a more powerful permission than managing resources**, and Contributor deliberately lacks it. You, the subscription **Owner**, do the granting. The role that manages the locks does not hold the keys.

**Three terms before you type.** **RBAC** (role-based access control) is how Azure decides who may do what: a **role assignment** is always a triple — a *principal* (an objectId), a *role definition* (`Key Vault Secrets User`) and a *scope* (one vault, a resource group, the subscription), and a role granted high up inherits downwards. Roles live on two planes: **control plane** roles (Owner, Contributor) manage resources — create, configure, delete — while **data plane** roles (Key Vault Secrets User, Storage Blob Data Contributor) touch what is *inside* them. That split explains this section: the pipeline's Contributor can build a vault but can neither grant roles nor read a secret, and even you as Owner get `Forbidden` on a secret until you hold a data-plane role.

📖 **Theory:** [role assignments and the two planes](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes)) · [what RBAC is](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#mikä-on-rbac) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#what-is-rbac)) · [Azure RBAC overview](https://learn.microsoft.com/en-us/azure/role-based-access-control/overview)

### Step 5: Make yourself the PostgreSQL Entra admin

The **Entra admin** is a server-level setting, not a database role: it names one Entra object (you) by **objectId** and tenant and gives it superuser-like rights, so that *someone* can create the database roles for everyone else. The two lookups below fetch your **UPN** (your sign-in name) and your objectId from Entra ID.

📖 **Theory:** [Entra admin, principal, GRANTs](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#entra-admin-tietokantaprincipal-ja-grantit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#the-entra-admin-the-database-principal-and-the-grants)) · [UPN and objectId](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#sanasto-entra-id-tenant-service-principal-ja-tunnisteet) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#vocabulary-entra-id-tenant-service-principal-and-the-identifiers))

```powershell
$Upn = az ad signed-in-user show --query userPrincipalName --output tsv
$Oid = az ad signed-in-user show --query id --output tsv

az postgres flexible-server microsoft-entra-admin create `
  --resource-group $ResourceGroup `
  --server-name $PgServer `
  --display-name $Upn `
  --object-id $Oid `
  --type User
```

(The command group was called `ad-admin` in older CLI versions; current versions only know `microsoft-entra-admin`, so update the CLI if yours complains.)

**Check the first two lines before you run the third:** `az ad signed-in-user show` answers from the tenant of your *default* subscription. On a student subscription that is the only one you have, so the UPN and object id are yours. If you work with several tenants (a course staff member does), `$Upn` can silently be the wrong person — and PostgreSQL will register an admin who can never log in. `az account show --query user.name` tells you which account the CLI is using for the subscription you are deploying to.

![az postgres flexible-server microsoft-entra-admin create, then microsoft-entra-admin list showing your account as a User admin with its object id](images/cli-entra-admin-create.png)

**What does this do?** Registers *your* Entra account as an administrator the PostgreSQL server trusts. You need it for exactly one job: creating the app's database principal in the next step.

### Step 6: Log in to Postgres with a token — no password

Get a database access token and use it as your `psql` password (your Assignment 3 firewall rule for your own IP must still exist — recreate it if you removed it):

```powershell
$env:PGPASSWORD = az account get-access-token --resource-type oss-rdbms --query accessToken --output tsv

docker run --rm -it -e PGPASSWORD postgres:16 `
  psql "host=$PgServer.postgres.database.azure.com dbname=postgres user=$Upn sslmode=require"
```

![docker run psql with the token in PGPASSWORD: psql 16 connected over TLS, select current_user returns your Entra account](images/cli-psql-token-login.png)

**Pause on what just happened:** you are inside your Azure database and *no password was typed or stored* — the token in `PGPASSWORD` is a ~1-hour credential minted from your `az login` session. This is the exact mechanism your app will use from section D on.

### Step 7: Create the app's database principal and grant its rights

At the `psql` prompt (connected to the `postgres` maintenance database), create a database role mapped to the web app's managed identity — **the name must match your App Service name exactly**, because that is how PostgreSQL ties the role to the token it will later receive. The two `false` arguments mean *not an admin* and *no multi-factor requirement* (a service cannot answer an MFA prompt). The `GRANT`s that follow are ordinary PostgreSQL: `USAGE` on the schema lets the role *see* the tables, `CREATE` lets it make new ones, and the four **DML** rights (`SELECT, INSERT, UPDATE, DELETE`) let it work with the rows — nothing more.

📖 **Theory:** [pgaadauth_create_principal and GRANTs](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#entra-admin-tietokantaprincipal-ja-grantit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#the-entra-admin-the-database-principal-and-the-grants)) · [PostgreSQL GRANT](https://www.postgresql.org/docs/current/sql-grant.html)

```sql
select * from pgaadauth_create_principal('app-cloud26-<your-name>-dev', false, false);
```

Then switch to the application database and grant — quotes are required (the role name contains hyphens):

```sql
\c campusevents

GRANT USAGE, CREATE ON SCHEMA public TO "app-cloud26-<your-name>-dev";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO "app-cloud26-<your-name>-dev";

\q
```

![psql: pgaadauth_create_principal returns Created role for app-cloud26-ture08-dev, \c campusevents, both GRANT statements answer GRANT, and pg_roles lists app-cloud26-ture08-dev and campusadmin with rolcanlogin t](images/cli-psql-create-principal-grants.png)

**Read the grants like a security reviewer:** the app can read and write rows, and create tables (it runs `EnsureCreated` on a fresh database). It can **not** drop the database, manage roles, or touch other schemas. Compare that to `campusadmin`, which can do all of it — this is least privilege applied to a database, and it means a compromised app is a much smaller disaster than a leaked admin password.

### Step 8: Grant Key Vault access — two roles, two reasons

Key Vault's data-plane roles are deliberately narrow: **Key Vault Secrets User** may read secret values and nothing else — the right role for an application; **Key Vault Secrets Officer** may also create, update and delete them — the right role for the human who sets the value. The commands use `--assignee-object-id` together with `--assignee-principal-type`: that form states who the principal is instead of asking the Graph API to guess, so it also works in pipelines and across tenants.

📖 **Theory:** [Key Vault RBAC roles](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#key-vault-rbac--roolit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#key-vault-rbac-roles)) · [the CLI form that always works](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes)) · [Key Vault RBAC guide](https://learn.microsoft.com/en-us/azure/key-vault/general/rbac-guide)

```powershell
$KvId = az keyvault show --name $VaultName --query id --output tsv

# The app may READ secrets (and nothing else)
$AppPrincipal = az webapp identity show `
  --resource-group $ResourceGroup `
  --name $AppName `
  --query principalId --output tsv

az role assignment create `
  --assignee-object-id $AppPrincipal --assignee-principal-type ServicePrincipal `
  --role "Key Vault Secrets User" --scope $KvId

# You may WRITE secrets (you set the value in the next step)
az role assignment create `
  --assignee-object-id $Oid --assignee-principal-type User `
  --role "Key Vault Secrets Officer" --scope $KvId
```

Note `--scope $KvId`: the roles apply to **this one vault**, not the resource group. Scope is the second half of least privilege — the right role at the *smallest* scope. And note the `--assignee-object-id` + `--assignee-principal-type` pair instead of a plain `--assignee`: a managed identity is not always findable by a directory lookup the moment it is created (Assignment 5 taught you that for the pipeline identity), and the explicit form skips the lookup entirely.

![az role assignment create for the app identity (Key Vault Secrets User) and for yourself (Key Vault Secrets Officer), then az role assignment list on the vault scope showing both rows](images/cli-kv-role-assignments.png)

### Step 9: Set the one secret that must exist

Generate a strong key and store it — Key Vault is its only home. Every `secret set` creates a new **version**; a reference without a version number (Step 12) always means the latest, so rotating the key later is just another `secret set`. [wiki: versions](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#nimi-versio-ja-soft-delete) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#name-version-and-soft-delete))

```powershell
$ApiKey = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')

az keyvault secret set `
  --vault-name $VaultName `
  --name AdminApiKey `
  --value $ApiKey `
  --output none   # the value is already in your terminal — no need to print it again

# Keep $ApiKey in this terminal — you will use it as the CLIENT in section E
```

![az keyvault secret set with --output none, then az keyvault secret list showing AdminApiKey enabled — the list never shows values; the first attempts were refused with Forbidden for about six minutes after the role assignment](images/cli-kv-secret-set.png)

The Portal shows the same list under Key vault → **Objects → Secrets**: one row, `AdminApiKey`, status Enabled, no value column — values are only ever shown one version at a time, behind a click, to someone who holds a data-plane role.

![Portal, kv-cloud26-ture08-dev → Secrets: a single row AdminApiKey, Status Enabled, no expiration date](images/portal-keyvault-secrets.png)

If the `secret set` answers `Forbidden … Caller is not authorized`, you are watching **RBAC propagation**: the Secrets Officer role from Step 8 takes a few minutes to reach the Key Vault data plane — about six minutes in the staff run. The error message even says so ("please observe propagation time"). Wait and retry; nothing is wrong.

Why does this one stay a secret at all? The admin API's *callers* are humans and scripts outside Azure — they have no managed identity, so *something* must be presented. (The grown-up alternative is real user authentication with Entra ID — see the summary — but an API key demonstrates the vault pattern without a week of OAuth.)

</details>

---

## Guided section D — The cutover PR: passwordless code and the locked door

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

Everything is prepared; now the app switches over. One PR carries all three changes — the passwordless connection, the Key Vault reference, and the API lock — because they are one logical change: *stop trusting the network, start trusting identity*.

### Step 10: The token-refreshing data source

Two library pieces do the work here. **`DefaultAzureCredential`** (from `Azure.Identity`) is one class that finds a credential wherever the code runs — the managed identity in App Service, your `az login` on your laptop — and hands back a signed **token** for a given *audience* (here PostgreSQL's, `https://ossrdbms-aad.database.windows.net/.default`); the token lives about an hour and is never stored. **`NpgsqlDataSourceBuilder.UsePeriodicPasswordProvider`** plugs that token in as the connection's password and refreshes it on a timer, so the connection string itself can lose its `Password=`.

📖 **Theory:** [DefaultAzureCredential](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#mitä-defaultazurecredential-tekee) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#what-does-defaultazurecredential-do)) · [how the token flow works](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#token-pohjainen-autentikointi) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#token-based-authentication)) · [Npgsql sample](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#entra-admin-tietokantaprincipal-ja-grantit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#the-entra-admin-the-database-principal-and-the-grants))

New branch. Add the identity SDK:

```powershell
dotnet add CampusEvents package Azure.Identity
```

In `Program.cs`, replace the single `AddDbContext` registration from Assignment 3 with a branch:

```csharp
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");

if (connectionString is not null &&
    !connectionString.Contains("Password=", StringComparison.OrdinalIgnoreCase))
{
    // Passwordless: authenticate as this app's managed identity.
    // The token (~1 h lifetime) is fetched and refreshed automatically.
    var credential = new DefaultAzureCredential();
    var dataSourceBuilder = new NpgsqlDataSourceBuilder(connectionString);
    dataSourceBuilder.UsePeriodicPasswordProvider(
        async (_, ct) => (await credential.GetTokenAsync(
            new TokenRequestContext(["https://ossrdbms-aad.database.windows.net/.default"]), ct)).Token,
        TimeSpan.FromMinutes(45),  // refresh well before the ~60 min expiry
        TimeSpan.FromSeconds(10)); // on failure, retry quickly

    var dataSource = dataSourceBuilder.Build();
    builder.Services.AddDbContext<AppDbContext>(options => options.UseNpgsql(dataSource));
}
else
{
    // Local development: docker-compose PostgreSQL with a password. Unchanged.
    builder.Services.AddDbContext<AppDbContext>(options => options.UseNpgsql(connectionString));
}
```

New usings at the top:

```csharp
using Azure.Core;
using Azure.Identity;
using Npgsql;
```

**Three things worth understanding here:**

| Detail | Why |
|--------|-----|
| The branch condition | One build, two environments: Azure's connection string has no `Password=` → identity path; your local docker string does → password path. Backing services, final form |
| `UsePeriodicPasswordProvider` | Tokens expire; a fixed token would break the app within the hour. Npgsql calls your callback on schedule and uses the fresh token as the "password" for new connections |
| `DefaultAzureCredential` | In App Service it resolves to the managed identity; on your laptop it would resolve to your `az login`. Same code everywhere — the credential *chain* picks the environment's identity |

Your integration tests are unaffected: the test factory removes the DbContext registration either way, and without a connection string the else-branch registers a context the tests immediately replace.

### Step 11: Cut the password out of the connection string

In `main.bicep`, replace the `ConnectionStrings__DefaultConnection` app setting value. The username becomes **the app's own name** (that is the principal you created in Step 7), and `Password=` disappears:

```bicep
        {
          name: 'ConnectionStrings__DefaultConnection'
          value: 'Host=${postgres.outputs.serverFqdn};Database=${databaseName};Username=${appName};Ssl Mode=Require'
        }
```

Look at that line again: **a connection string you could paste on a billboard.** Host, database, username — all public-ish facts. The authentication is not *in* the string anymore; it is in *who is asking*.

### Step 12: The Key Vault reference

A **Key Vault reference** is an ordinary App Service app setting whose *value* is a pointer — `@Microsoft.KeyVault(SecretUri=…)`. At startup App Service follows the pointer with the app's managed identity and injects the real value, so your code reads plain configuration and never holds a vault SDK, a URL or a credential. In the Portal each reference shows a green or red status; Step 15 reads the same status from the CLI.

📖 **Theory:** [Key Vault references](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#key-vault--referenssit-app-servicessä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#key-vault-references-in-app-service)) · [Key Vault references in App Service](https://learn.microsoft.com/en-us/azure/app-service/app-service-key-vault-references)

Add one more app setting next to it:

```bicep
        {
          name: 'AdminApiKey'
          value: '@Microsoft.KeyVault(SecretUri=${keyVault.outputs.vaultUri}secrets/AdminApiKey/)'
        }
```

**How this works:** App Service sees the `@Microsoft.KeyVault(...)` marker, uses the web app's **managed identity** to fetch the secret (allowed by the Step 8 role), and hands your code a plain configuration value. The app has no Key Vault SDK, no vault URL knowledge, no code change. The trailing `/` (no version) means *latest* — rotate the secret in the vault and the app picks it up without any redeploy. And notice what Bicep contains: a **pointer**, not a value. The template stays safe to version-control.

### Step 13: Lock the admin endpoints

An **API key** is the simplest credential for callers that have no identity of their own — scripts, curl, a classmate's test — a shared secret sent in a header. The lock is an **endpoint filter**: a small class ASP.NET Core runs *before* the endpoint's handler, which can short-circuit the request with its own result. Two details of its design matter. It answers **401 Unauthorized** ("I do not know who you are") when the key is missing or wrong — not 403, which would mean "I know you and still say no". And it **fails closed**: if the key is not configured at all, it answers 503 and refuses everything rather than letting everyone in.

📖 **Theory:** [401 vs 403](https://github.com/xamk-mire/Xamk-wiki/blob/main/C%23/fin/04-Advanced/WebAPI/HTTP-Reference.md#401-vs-403--yleinen-sekaannus) *(Finnish)* · [authentication vs. authorization](https://github.com/xamk-mire/Xamk-wiki/blob/main/C%23/fin/04-Advanced/Authentication/README.md#autentikointi-vs-autorisaatio) *(Finnish)* · [Minimal API endpoint filters](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/minimal-apis/min-api-filters)

Create `RequireApiKey.cs` next to `Program.cs`:

```csharp
namespace CampusEvents;

/// <summary>
/// Endpoint filter: admin operations require the X-Api-Key header.
/// The expected key comes from configuration — in Azure via a Key Vault
/// reference, locally from appsettings.Development.json.
/// </summary>
public class RequireApiKey : IEndpointFilter
{
    public async ValueTask<object?> InvokeAsync(
        EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        var expected = context.HttpContext.RequestServices
            .GetRequiredService<IConfiguration>()["AdminApiKey"];

        if (string.IsNullOrEmpty(expected))
        {
            // Fail CLOSED: no configured key means nobody gets in —
            // never "no key configured, so let everyone in".
            return Results.Problem(
                "AdminApiKey is not configured.",
                statusCode: StatusCodes.Status503ServiceUnavailable);
        }

        var provided = context.HttpContext.Request.Headers["X-Api-Key"].ToString();

        if (provided != expected)
        {
            return Results.Unauthorized();
        }

        return await next(context);
    }
}
```

The filter lives in the `CampusEvents` namespace; `Program.cs` uses top-level statements in the global namespace, so add one more using at the top of `Program.cs` or the build fails with `CS0246: The type or namespace name 'RequireApiKey' could not be found` (the course staff's first build did):

```csharp
using CampusEvents;
```

Attach it to the three **admin** operations — event create, update, and delete — by appending one call to each mapping in `Program.cs`:

```csharp
app.MapPost("/api/events", /* ...unchanged handler... */)
    .AddEndpointFilter<RequireApiKey>();

app.MapPut("/api/events/{id:guid}", /* ...unchanged handler... */)
    .AddEndpointFilter<RequireApiKey>();

app.MapDelete("/api/events/{id:guid}", /* ...unchanged handler... */)
    .AddEndpointFilter<RequireApiKey>();
```

**What stays open, and why:** listing events, viewing an event, and registering are the *public product* — locking them would defeat the app's purpose. Create/update/delete are *administration*. Drawing this line explicitly is the actual security design work; the filter is just plumbing. (Note the registration endpoint keeps its Assignment 6 logging — an open endpoint deserves *more* observability, not less.)

For local development, add the key to `appsettings.Development.json`:

```json
{
  "AdminApiKey": "local-dev-key"
}
```

Is that a Level 1 sin — a "secret" in the repo? Borderline, and worth being precise about: this value only works against your laptop. The *real* key exists only in Key Vault and never enters the repo. (The purist's tool is `dotnet user-secrets`, which keeps even dev keys out of the repo — a fine upgrade if you want it.)

### Step 14: Ship the cutover

```powershell
dotnet test
dotnet format
git add .
git commit -m "Passwordless PostgreSQL via managed identity; admin API behind Key Vault key"
git push -u origin passwordless-cutover
```

PR → gates → merge → deploy. Read this PR's what-if with the previous one in mind: the web app shows up as `~ Modify` again with the same `siteConfig` noise and **no mention of the app settings you changed** — ARM does not diff the `appSettings` list in what-if. The connection string and the Key Vault reference still land (Step 15 proves it); what-if is simply blind to them. The smoke test at the end of the pipeline is now load-bearing: if the managed identity, the database principal, or the vault reference is misconfigured, `/health` fails and the pipeline turns red *before* you go looking. (If it does: the troubleshooting table below covers the three classic causes.)

![What-if of the cutover PR: only ~ Modify lines with siteConfig noise for the web app, the usual = Nochange and * Ignore lines — 0 to create, the app-setting changes are not listed](images/actions-log-what-if-cutover.png)

</details>

---

## Guided section E — Prove it

<details>
<summary><strong>Show section</strong></summary>

### Why this step?

"It deployed" is not "it is secured". Collect the evidence — most of it goes in your submission.

### Step 15: The passwordless proof

The Key Vault reference's **status** (`Resolved`, `AccessToKeyVaultDenied`, `SecretNotFound`, …) is what tells you the identity really reached the vault; the app settings list only shows the raw pointer. [wiki: reference status and what each value means](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#vianetsintä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#troubleshooting))

```powershell
az webapp config appsettings list `
  --resource-group $ResourceGroup --name $AppName `
  --query "[].{name:name, value:value}" --output table
```

![az webapp config appsettings list after the cutover: ConnectionStrings__DefaultConnection with Username=app-cloud26-ture08-dev and no Password, AdminApiKey as a @Microsoft.KeyVault(SecretUri=…) reference, the storage key still present until Exercise 2](images/cli-appsettings-passwordless.png)

Read the connection string in the output: **no password anywhere**. Screenshot it (this screenshot used to be impossible — the old one would have leaked your password). Note what the list shows for `AdminApiKey`: the *reference*, not the value — the CLI prints the configuration as written, and the resolution happens inside App Service. Then confirm the app actually works through the identity path:

```powershell
curl -s "https://$AppName.azurewebsites.net/health"
# → Healthy — that response just round-tripped through a token-authenticated DB connection
```

In the Portal, App Service → **Environment variables**: the `AdminApiKey` row shows **Source: Key vault** with a green check — the Key Vault reference resolved — while the other rows say *App Service*. Screenshot that too.

![Portal, app-cloud26-ture08-dev → Environment variables after the whole assignment: AdminApiKey with Source "Key vault" and a green check, APPLICATIONINSIGHTS_CONNECTION_STRING, ConnectionStrings__DefaultConnection and Storage__BlobEndpoint with Source "App Service"; four settings, no password, no storage key](images/portal-environment-variables-keyvault.png)

The picture above is the end state after Exercise 2 as well: four settings, none of them a secret, and the one value that still has to be secret is fetched from the vault. The same status from the CLI, for the submission or a script:

```powershell
$AppId = az webapp show --resource-group $ResourceGroup --name $AppName --query id --output tsv
az rest --method get `
  --url "https://management.azure.com$AppId/config/configreferences/appsettings?api-version=2023-12-01" `
  --query "value[].{setting:name, status:properties.status, vault:properties.vaultName, identity:properties.identityType, details:properties.details}" --output table
```

![Key Vault reference status from the CLI: AdminApiKey Resolved, vault kv-cloud26-ture08-dev, identity SystemAssigned, Reference has been successfully resolved](images/cli-kv-reference-status.png)

If the status is anything but `Resolved`, the `details` column names the reason — a missing identity, a missing role, or a typo in the URI — before you go looking in the app's logs.

### Step 16: The locked-door demo

Without the key — the door holds:

```powershell
$app = "https://$AppName.azurewebsites.net"

curl -s -o /dev/null -w "%{http_code}`n" -X POST "$app/api/events" `
  -H "Content-Type: application/json" `
  -d '{"title":"Intruder event","description":"Nobody asked for this","startsAtUtc":"2026-12-01T18:00:00Z","location":"X","capacity":5}'
# → 401
```

With the key (the `$ApiKey` from Step 9) — full admin round-trip:

```powershell
curl -s -X POST "$app/api/events" `
  -H "Content-Type: application/json" -H "X-Api-Key: $ApiKey" `
  -d '{"title":"Locked-door test","description":"Created from the locked-door demo","startsAtUtc":"2026-12-01T18:00:00Z","location":"D113","capacity":5}'
# → 201 + the created event JSON (note its id)
# (description is required and startsAtUtc must be in the future — a 400 here is validation, not the lock)

curl -s -o /dev/null -w "%{http_code}`n" -X DELETE "$app/api/events/<id-from-above>" `
  -H "X-Api-Key: $ApiKey"
# → 204
```

![The locked-door demo: POST without X-Api-Key → 401, POST with the key → 201 and the event JSON, DELETE with the key → 204, DELETE with a wrong key → 401, GET /api/events without any key → 200](images/cli-locked-door.png)

Screenshot the 401 and the 201/204 together — that pair is the access control working. Add the fourth line from the picture to your own run: a *wrong* key must also give 401, and the public listing must still answer 200 without any header — the door is locked, the shop is open.

### Step 17: The RBAC audit

An **RBAC audit** lists every role assignment that touches your resources and asks of each: who, which role, which scope, why. Because roles inherit down the scope tree, `--resource-group` would hide both the subscription-level Owner and the vault-scoped data-plane roles — `--all` with a scope filter shows the whole picture.

📖 **Theory:** [scope inheritance and the audit command](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes))

Close the loop by reading who may do what in your world:

```powershell
$SubscriptionId = az account show --query id --output tsv
az role assignment list --all `
  --query "[?contains(scope, '$ResourceGroup') || ends_with(scope, '$SubscriptionId')].{principal:principalName, type:principalType, role:roleDefinitionName, scope:scope}" `
  --output table
```

Why `--all` with a filter, and not `--resource-group`? A resource-group listing shows assignments *at* the group and above it, but **not the ones below it** — and the two rows you just created live on the vault, a child of the group. `--all` lists the whole subscription; the filter keeps the rows whose scope is your subscription root or anything inside your resource group. Read the `scope` column carefully: it is the smallest-scope half of least privilege, made visible.

![az role assignment list --all, filtered: you as Owner on the subscription, the pipeline identity as Contributor on the resource group, the app identity as Key Vault Secrets User on the vault, you as Key Vault Secrets Officer on the vault](images/cli-rbac-audit.png)

For your answers document, explain every row in one line each. You should be able to account for at least:

| Principal | Role | Scope | Why it exists |
|-----------|------|-------|----------------|
| You | Owner | subscription | Azure for Students default — you granted everything else |
| Pipeline service principal | Contributor | resource group | Deploys resources (Assignment 5) — cannot grant roles, and now you know why that is a feature |
| App's managed identity | Key Vault Secrets User | **the vault only** | Reads `AdminApiKey` — nothing more, nowhere else |
| You | Key Vault Secrets Officer | the vault | Sets/rotates the secret |

Also answer honestly: is Contributor-on-the-whole-RG really the *least* privilege the pipeline needs? (It is the pragmatic course choice — but name one narrower alternative and one thing it would break or complicate.)

</details>

---

# Independent exercises

## Exercise 1: Kill the last password

<details>
<summary><strong>Show section</strong></summary>

This is the **contract** step of expand–contract: the new path (identity) is proven in section E, so the old one (the password) can go — `passwordAuth: 'Disabled'` on the server, the parameter chain out of Bicep, the GitHub secret deleted. After it, the server has no password to leak. [wiki: expand–contract](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#expand-contract-riskialtis-muutos-kahdessa-prssä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#expand-contract-a-risky-change-in-two-prs)) · [wiki: passwordAuth Disabled](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#miksi-tämä-on-parempi-kuin-salasana) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#why-is-this-better-than-a-password))

The `campusadmin` password still exists — unused by the app, but alive in GitHub and on the server. Finish the contract phase:

1. In `postgres.bicep`, set `passwordAuth: 'Disabled'` — and think through the blast radius first: `campusadmin` stops working entirely; your Entra admin login (Step 6) becomes the only human path in; local docker is untouched
2. Remove the now-meaningless `postgresAdminPassword` parameter chain: the `@secure()` param in both Bicep files, the `administratorLogin*` properties, and the `--parameters postgresAdminPassword=...` lines in your deploy workflow
3. Run the PR — read the what-if diff carefully before merging, then verify `/health` after deploy. Expect one explicit line, `passwordAuth: "Enabled" => "Disabled"`, and **no** line for the removed `administratorLogin*` properties: ARM treats them as write-only, so what-if cannot show them going away. The deploy succeeds anyway — the staff run's did — and the server simply stops accepting passwords

![What-if of the Exercise 1 PR: ~ flexibleServers with properties.authConfig.passwordAuth Enabled => Disabled, the usual noise, 5 to modify, nothing to delete](images/actions-log-what-if-ex1.png)

4. Delete `PG_PASSWORD` from GitHub secrets (`gh secret delete PG_PASSWORD`, or Settings → Secrets), and state the end result in your answers: what remains in GitHub is `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` — all three are **identifiers, not secrets**. Zero real secrets in the pipeline

![gh secret delete PG_PASSWORD, then gh secret list: only AZURE_CLIENT_ID, AZURE_SUBSCRIPTION_ID and AZURE_TENANT_ID remain](images/cli-gh-secrets-after.png)

![GitHub → Settings → Secrets and variables → Actions after Exercise 1: Repository secrets AZURE_CLIENT_ID, AZURE_SUBSCRIPTION_ID and AZURE_TENANT_ID, no environment secrets](images/github-secrets-after.png)

5. One sentence: why should you *not* also delete the Entra admin you created in Step 5?

</details>

---

## Exercise 2: Storage without keys

<details>
<summary><strong>Show section</strong></summary>

Same idea, different service. A storage **account key** is a never-expiring master password; the identity-based alternative is a **data-plane role** on the account — **Storage Blob Data Contributor** for read and write — and a `BlobContainerClient` built from the account's URL plus `DefaultAzureCredential`. Note the same trap as with Key Vault: Owner on the resource group does not let you read a blob; you need the data-plane role too. [Blob Storage — access control](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Blob-Storage.md#pääsynhallinta-avaimet-sas-ja-entra-id) *(Finnish)* · [wiki: data plane](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes))

Secret inventory row 2 is still open: the storage connection string carries the **account key** — a Level 2 secret that never expires. Give blob access the same upgrade the database got. Everything you need, you already know:

1. **Grant the data-plane role.** The app's managed identity (and you, for local testing) get **Storage Blob Data Contributor**, scoped to the storage account only:

```powershell
$AppPrincipalId = az webapp identity show `
  --resource-group $ResourceGroup `
  --name $AppName `
  --query principalId --output tsv

$StorageId = az storage account show `
  --resource-group $ResourceGroup `
  --name "stcloud26${YourName}dev" `
  --query id --output tsv

az role assignment create `
  --assignee-object-id $AppPrincipalId `
  --assignee-principal-type ServicePrincipal `
  --role "Storage Blob Data Contributor" `
  --scope $StorageId

# ...and yourself, for local development ($Oid from Step 5):
az role assignment create `
  --assignee-object-id $Oid --assignee-principal-type User `
  --role "Storage Blob Data Contributor" `
  --scope $StorageId
```

   (Remember Assignment 3's `--auth-mode key` footnote? *This* is the data-plane role it was talking about — Owner manages the account but cannot read a single blob without it.)

2. **Switch the client to identity.** Replace the connection-string registration in `Program.cs`:

```csharp
var blobEndpoint = builder.Configuration["Storage:BlobEndpoint"];

if (blobEndpoint is not null)
{
    builder.Services.AddSingleton(new BlobContainerClient(
        new Uri($"{blobEndpoint}posters"), new DefaultAzureCredential()));
}
```

   The poster endpoints' `if` condition follows the same variable. `DefaultAzureCredential` is the same class the database data source uses — managed identity in Azure, your `az login` locally.

3. **Simplify the Bicep.** Replace the `ConnectionStrings__Storage` app setting with `Storage__BlobEndpoint` = the storage module's `blobEndpoint` output — and delete the `existing` reference and the `dependsOn`. Notice *why* they can go: the only reason `listKeys()` existed was the key. No secret, no ceremony.
4. **Prove it.** Ship through the pipeline, upload and view a poster, then `az webapp config appsettings list` — no `AccountKey=` anywhere. Row 2 of the inventory: closed.

![Poster round-trip without a key: POST the Assignment 3 poster.jpg to /api/events/{id}/poster → 204, GET it back → 200 image/jpeg, with the app settings list showing Storage__BlobEndpoint and no AccountKey](images/cli-poster-keyless.png)

If the upload answers **500** right after the deploy while everything else works, give the storage role a few minutes: the *data-plane* role (Storage Blob Data Contributor) propagates like the Key Vault one did in Step 9, and `DefaultAzureCredential` has no way to know it is early.

</details>

---

## Exercise 3: Tests for the lock

<details>
<summary><strong>Show section</strong></summary>

A security control without a test is one refactor away from silently disappearing:

1. Add integration tests: `POST /api/events` **without** the header → 401; **with** the right key → 201; bonus: with a *wrong* key → 401
2. The test factory needs the key in configuration — extend `TestAppFactory` with `builder.UseSetting("AdminApiKey", "test-key")` (or `ConfigureAppConfiguration`). Without it every admin test fails with **503**, not 401: the filter fails closed exactly as designed, and the test suite is the first place you see it
3. Also assert the open endpoints stay open: registration without any key still works — the test that fails if someone over-locks
4. Ship through the pipeline; the gates now defend the door. A model `AdminApiKeyTests.cs` and the factory change are in [Solution/CampusEvents.Tests/](Solution/CampusEvents.Tests/) — write yours first

![CI log of the Exercise 3 PR: eight tests passed, including CreateEvent_WithoutApiKey_ReturnsUnauthorized, CreateEvent_WithWrongApiKey_ReturnsUnauthorized, CreateEvent_WithApiKey_ReturnsCreated and Register_WithoutApiKey_StillWorks](images/actions-log-tests-lock.png)

</details>

---

## Exercise 4: AI threat model

<details>
<summary><strong>Show section</strong></summary>

A **threat model** is a structured list of "what could go wrong, from whose hands, with what damage" for one system — the usual checklist is **STRIDE** (Spoofing, Tampering, Repudiation, Information disclosure, Denial of service, Elevation of privilege). You are not asked to be complete; you are asked to be honest about the three or four threats that matter for *this* app, and to say for each whether something you built this week addresses it. 📖 [Threat modeling (Microsoft SDL)](https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats) · [OWASP threat modeling](https://owasp.org/www-community/Threat_Modeling)

Put your AI tool in the attacker's chair:

1. Describe the final architecture to AI (app, DB with Entra auth, Key Vault, pipeline with OIDC, alerts, open + locked endpoints) and ask for a **threat model**: "list the top 5 remaining attack paths, ranked by likelihood × impact, with one mitigation each"
2. For each finding, judge it: **real and worth fixing here**, **real but out of course scope** (say what it would take), or **not applicable** (say why the AI is wrong)
3. Expect at least one finding about things this course consciously skipped (network isolation, rate limiting, real user auth) — connect it to the "what would production add" reflection you will write in the final assignment

</details>

---

## Exercise 5: Theory questions

<details>
<summary><strong>Show section</strong></summary>

Answer the questions in [questions.md](questions.md).

</details>

---

# Summary — what did we learn?

| Concept | What we learned |
|--------|--------------|
| **The secret hierarchy** | Hardcoded → config → env var → vault → *no secret at all*; every migration this course made climbed it |
| **Managed Identity** | An identity welded to the resource: nothing to store, nothing to leak, ~1 h tokens minted on demand |
| **Passwordless PostgreSQL** | Entra auth + `pgaadauth_create_principal` + token-refreshing Npgsql data source; the connection string becomes public-safe |
| **Keyless Blob Storage** | Same upgrade for files: data-plane role (Storage Blob Data Contributor) + `DefaultAzureCredential` — the never-expiring account key leaves the configuration |
| **Expand–contract** | Additive PR first (both auth modes live), cutover second, `passwordAuth` off last — no step can strand you broken |
| **Key Vault + references** | Bicep ships the *pointer*, a human ships the *value* once; the app reads plain config; rotation needs no redeploy |
| **RBAC + least privilege** | Right role at the smallest scope; Contributor manages resources but cannot grant access — the pipeline holds no keys |
| **Fail closed** | Missing key config → 503 for admins, never open-for-all |
| **The security boundary is a design decision** | Public product endpoints vs. admin endpoints — the filter enforces a line *you* drew |
| **API key's honest place** | Right pattern for machine callers at course scale; real user auth (Entra ID) is the production upgrade |

---

## Submission

<details>
<summary><strong>Show section</strong></summary>

**All returns go to the Learn platform.** Submit only the items below — relevant screenshots, your answers, and links to your working Azure app. Do not upload code or Bicep files; screenshots are enough.

- [ ] Screenshot: the expand PR's what-if — identity + authConfig modifications, vault creation, nothing deleted (Step 4)
- [ ] Screenshot: `psql` connected with a token — the prompt after Step 6, no password used
- [ ] Screenshot: the `pgaadauth_create_principal` result and your GRANT statements (Step 7)
- [ ] Screenshot: app settings list with the **passwordless connection string** visible (Step 15)
- [ ] Screenshot: the green Key Vault reference in Environment variables (Step 15)
- [ ] **Link:** your app's `/health` URL — Healthy over an identity-authenticated database connection
- [ ] Screenshot: the 401 / 201 / 204 trio from the locked-door demo (Step 16)
- [ ] In your answers document: the RBAC table with every row explained + your least-privilege verdict on the pipeline (Step 17)
- [ ] Screenshot: exercise 1 — the what-if for `passwordAuth: 'Disabled'` and the empty-ish GitHub secrets page afterwards
- [ ] Screenshot: exercise 2 — a poster uploading and rendering with **no `AccountKey=` in the app settings list** (show the list)
- [ ] Screenshot: exercise 3 — the new tests green in CI
- [ ] In your answers document: exercise 4 — the threat model with your verdicts per finding

Theory questions in [questions.md](questions.md) are **not** submitted — they are exam training (try first, then [example-answers.md](example-answers.md)).

**Checklist before submitting:**

- [ ] No `Password=` or `AccountKey=` anywhere in App Service configuration — and the app (posters included) works anyway
- [ ] The API key exists in exactly one place: Key Vault (the local dev key is a different value)
- [ ] Admin endpoints return 401 without the header; public endpoints work without it
- [ ] All changes went through PRs; the CLI session (section C) was access-granting only
- [ ] Database returned to your Assignment 7 schedule's expected state

</details>

---

## Next assignment

<details>
<summary><strong>Show section</strong></summary>

The machine is complete: it deploys itself, watches itself, guards its budget, and holds no secrets. Before the final demo, one more pass: the gaps a real first week would find — schema migrations through the pipeline, a second environment driven by configuration, a restore drill, a supply-chain gate, and transient-fault handling.

**[Assignment 9: Production readiness — the gaps a real first week would find](../09-Production-Readiness/README.md)**

</details>

---

## Support and troubleshooting

<details>
<summary><strong>Show section</strong></summary>

If you need help:
1. Identity problems almost always resolve to one of three things: the principal name does not match the app name exactly, a role/grant is missing, or you did not wait the 1–5 minutes RBAC propagation takes
2. Paste the full exception from App Insights (Assignment 6 skills!) to AI — `password authentication failed`, `permission denied for table`, and `403` from the vault each point to a *different* missing step
3. Ask classmates or the teacher

**Common problems:**

| Problem | Solution |
|---------|----------|
| `/health` answers an HTML page *Error 403 - This web app is stopped*; the deploy job fails with `Site Disabled (CODE: 403)` | Not identity at all: the F1 plan's 60 CPU-minutes/day are used up (the availability test alone is 1 440 calls a day). `az webapp show --query state` says `QuotaExceeded`. Wait for midnight UTC or scale to B1 — the staff run hit this during Exercise 1 |
| `/health` 503 after cutover: `password authentication failed for user "app-..."` | The DB principal is missing or misnamed — Step 7's name must equal the App Service name character for character; re-run `pgaadauth_create_principal` |
| `permission denied for table Events` | Grants missing or run in the wrong database — Step 7's `\c campusevents` matters; re-run the GRANTs there |
| Key Vault reference shows red ✗ | Managed identity missing (Step 1 deployed?) or Secrets User role missing (Step 8) — and give RBAC 1–5 min after fixing |
| Admin endpoints return 503 "AdminApiKey is not configured" | The reference did not resolve (see above) — the filter is failing closed, exactly as designed |
| `pgaadauth_create_principal` function does not exist | Entra auth not enabled on the server — did the section B PR actually deploy the `authConfig`? Check with `az postgres flexible-server show --query authConfig` |
| Token login (Step 6) rejected | You are not the Entra admin (Step 5), or the token expired (~1 h) — mint a new one; also confirm `--resource-type oss-rdbms` |
| psql: `connection … port 5432 failed: Connection refused` | Not the server being down — your laptop's IP has no firewall rule (Assignment 3), and Flexible Server refuses at the TCP level. Recreate it: `az postgres flexible-server firewall-rule create --resource-group $ResourceGroup --server-name $PgServer --name AllowMyLaptop --start-ip-address <ip> --end-ip-address <ip>` (note: `--server-name` is the server, `--name` is the rule) |
| `microsoft-entra-admin create` fails: `Tenant identifier … does not match the tenant identifier … of the server` | Your CLI resolved `$Upn`/`$Oid` in a different tenant than the subscription's (several tenants on one laptop). Check `az account show --query user.name` for the subscription; the course staff had to use the REST API with an explicit `tenantId` |
| `az role assignment create`: `Cannot find user or service principal in graph database` | Same multi-tenant cause, or a brand-new identity — use the `--assignee-object-id` + `--assignee-principal-type` form from Step 8 |
| Everything green but 401 *with* the correct key | Terminal `$ApiKey` no longer matches the vault (new session?) — read the current value: `az keyvault secret show --vault-name kv-... --name AdminApiKey --query value -o tsv` |
| What-if wants to delete the Entra admin | It appeared: the CLI-created admin (Step 5) is not in your Bicep — incremental deployments will not delete it, but you may add it to the template for full IaC coverage |

**Wiki materials:**
- [Azure Managed Identity](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md))
- [Azure Key Vault](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md))
- [Azure Database for PostgreSQL](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#microsoft-entra--autentikointi--yhteys-ilman-salasanaa) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#microsoft-entra-authentication--connecting-without-a-password))
- [CI/CD — expand–contract](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#expand-contract-riskialtis-muutos-kahdessa-prssä) ([🇬🇧 English](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#expand-contract-a-risky-change-in-two-prs))
- [Azure Blob Storage — access control](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Blob-Storage.md#pääsynhallinta-avaimet-sas-ja-entra-id) *(Finnish)*

**External links:**
- [Managed identities overview](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)
- [Entra authentication for PostgreSQL Flexible Server](https://learn.microsoft.com/en-us/azure/postgresql/flexible-server/concepts-azure-ad-authentication)
- [Key Vault references in App Service](https://learn.microsoft.com/en-us/azure/app-service/app-service-key-vault-references)
- [Azure RBAC overview](https://learn.microsoft.com/en-us/azure/role-based-access-control/overview)

</details>
