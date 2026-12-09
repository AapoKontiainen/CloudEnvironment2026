# Assignment 8 — Example answers (theory)

**Do not submit these.** They are training for the exam, and they are useful knowledge in the software industry. Answer the questions in [questions.md](questions.md) **in your own words first**, then open this file and compare.

A few sentences is enough. You will be asked why a connection string without a password is safe to show, what `UsePeriodicPasswordProvider` protects you from, and why the pipeline's Contributor role cannot grant access.

---

## Identity vs. secrets

### Question 1: A leaked token vs. a leaked password

**See:** Guided section A and [Managed Identity wiki](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md).

A database password is long-lived, works from anywhere, and grants everything `campusadmin` can do. A managed-identity token (1) **expires** in about an hour, so the window of abuse closes by itself; (2) is **scoped** — it is valid only for the audience it was minted for (`https://ossrdbms-aad.database.windows.net`), so it cannot be replayed against Key Vault or the management API; (3) maps to a **least-privilege principal** — the app's database role can read and write rows but not drop the database or manage roles; and (4) it is **never stored** — it lives in process memory and is fetched again on demand, so there is no file, secret store or pipeline variable to leak it from. Revocation is also simpler: delete the web app (or its identity) and the principal is gone.

### Question 2: The hierarchy, one attack per step

**See:** Guided section A and [wiki — identity vocabulary](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#sanasto-entra-id-tenant-service-principal-ja-tunnisteet) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#vocabulary-entra-id-tenant-service-principal-and-the-identifiers)).

- Hardcoded → **repo config**: a secret in source is in every clone, fork and `git log` forever; moving it to a config file at least lets you keep that file out of the repo.
- Repo config → **env var / GitHub secret**: a config file still gets committed by accident; an environment variable is injected at deploy time and never enters version control.
- Env var → **Key Vault**: an app setting is visible to anyone with Reader-level access to the app's configuration and ends up in deployment history and exports; a vault adds its own RBAC, audit log, versioning and rotation.
- Key Vault → **no secret**: a vault still holds a value that can be read and copied by anyone with the right role; an identity-based connection has nothing to copy, and its tokens expire.

### Question 3: DefaultAzureCredential

**See:** Step 10 and [wiki — the token flow](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#token-pohjainen-autentikointi) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#token-based-authentication)).

`DefaultAzureCredential` is a *chain*: it tries several credential sources in order and uses the first that works — environment variables (a service principal), a **managed identity** (via the App Service identity endpoint), and developer sources such as the **Azure CLI** login, Visual Studio, and the interactive browser. In App Service the managed identity wins because the identity endpoint exists; on your laptop it does not, so the chain falls through to your `az login` session. "Same code everywhere" is a security feature because there is no `if (production) use the real secret` branch to get wrong, no dev-only secret that could accidentally ship, and the production path is exercised by the same code you run locally — the environment chooses the identity, the code never holds one.

### Question 4: System-assigned vs. user-assigned

**See:** Step 1 and [wiki — system- vs. user-assigned](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#system-assigned-vs-user-assigned) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#system-assigned-vs-user-assigned)).

System-assigned: created with the web app, deleted with it, one-to-one. Right fit because exactly one resource needs it and the grants (database principal, Key Vault role) naturally belong to that one app. User-assigned would be better when several resources must share one identity and its grants — for example three App Services behind a load balancer, or the pipeline's identity in Assignment 5, which must exist *before* any app does and must survive the app being recreated from Bicep. With a user-assigned identity the database principal and the Key Vault roles survive a delete-and-redeploy of the web app; with system-assigned they have to be re-granted.

## Passwordless PostgreSQL

### Question 5: The billboard connection string

**See:** Step 11.

Not literally — "safe" means "contains no credential", not "contains no information". An attacker learns the server's public hostname, the database name and the application principal's name. None of that gets them in: the server only accepts an Entra token for that principal, and tokens are issued only to identities Entra knows — the app's managed identity, or an Entra admin you registered. They would additionally need to get past the firewall (only Azure services and your laptop's IP are allowed). What the string *does* help with is reconnaissance (which server to attack with a leaked token, which name to phish), which is why real production adds network isolation on top of identity.

### Question 6: `UsePeriodicPasswordProvider`

**See:** Step 10 and [wiki — the token flow](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#token-pohjainen-autentikointi) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#token-based-authentication)).

Npgsql uses the "password" only when it opens a *new* connection; the provider callback supplies a fresh token for that moment. A token fetched once at startup and pasted as a static password would work for about an hour; after that every new connection (pool growth, a connection recycled after idle time, an app restart) would fail with `password authentication failed`, and the app would appear to "randomly" break roughly 60 minutes after each restart — the classic symptom. The periodic provider refreshes the token every 45 minutes, well inside the lifetime, and retries quickly on failure.

### Question 7: Expand–contract

**See:** Section B, Exercise 1 and [wiki — expand–contract](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/CI-CD.md#expand-contract-riskialtis-muutos-kahdessa-prssä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Development-guidelines/eng/CI-CD.md#expand-contract-a-risky-change-in-two-prs)).

A single-step flip changes three things at once: Entra auth on the server, the app's authentication code, and the removal of the password. If any one is wrong — a misnamed principal, a missing grant, RBAC still propagating — the app is down and you cannot tell which change broke it. The staged order limits each step's blast radius: the expand PR (both auth modes on, identity and vault created) cannot break anything because the app does not use the new path yet; the cutover PR can fail only in the new path, and the old path still exists to roll back to; disabling passwords last happens only after the new path has been proven in production. Each step has exactly one thing that can go wrong, and a known way back.

### Question 8: App role vs. `campusadmin`

**See:** Step 7 and [wiki — principal and GRANTs](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Azure-Database-PostgreSQL.md#entra-admin-tietokantaprincipal-ja-grantit) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Azure-Database-PostgreSQL.md#the-entra-admin-the-database-principal-and-the-grants)).

Incident: a SQL injection or a bug in the admin endpoint lets an attacker run arbitrary SQL as the app. As the app's role they can read, insert, update and delete rows in `public` — bad, but bounded, and the backups (Assignment 3) cover it. As `campusadmin` the same hole gives `DROP DATABASE`, `CREATE ROLE ... SUPERUSER`-style escalation, and access to every other database on the server. The grants turn "the app was compromised" from a total loss into a data incident with a recovery path.

## Key Vault

### Question 9: Secret values do not belong in IaC

**See:** Step 3 and [wiki — name, version, soft delete](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#nimi-versio-ja-soft-delete) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#name-version-and-soft-delete)).

A value written into a Bicep template leaks into (1) **version control** — every clone and the whole history, (2) **deployment history** — ARM stores template parameters and outputs for each deployment, readable by anyone with Reader on the resource group, and (3) **what-if and pipeline logs** — the diff prints the property, and the Actions log keeps it. Bicep should create the *vault* (the place) and, if anything, a *reference* to a secret; the value goes in once through a channel that is not persisted — the CLI session in section C.

### Question 10: How a Key Vault reference works

**See:** Step 12 and [wiki — Key Vault references](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Key-Vault.md#key-vault--referenssit-app-servicessä) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Key-Vault.md#key-vault-references-in-app-service)).

The app setting's value is `@Microsoft.KeyVault(SecretUri=https://kv-….vault.azure.net/secrets/AdminApiKey/)`. When the app starts (and periodically afterwards), **App Service itself** — not your code — calls Key Vault with the web app's **managed identity**, which is allowed because the identity holds **Key Vault Secrets User** on that vault. App Service injects the resolved value as the environment variable, so `IConfiguration["AdminApiKey"]` is a plain string; the application has no Key Vault SDK and no vault URL in code. Rotation needs no redeploy because the reference has no version in it: App Service re-resolves "latest", and a restart (or the periodic refresh) picks the new value up. The Portal's Environment variables blade shows the resolution status per setting.

### Question 11: The local dev key

**See:** Step 13.

The value in `appsettings.Development.json` only works against your laptop's docker-compose database and your local process; it unlocks nothing in Azure, where the real key lives only in Key Vault. The honest argument is "a secret that protects nothing is not a secret". It stops being acceptable the moment the same value is reused anywhere real — if someone copies `local-dev-key` into the vault "to keep things simple", or if the Development environment is ever reachable from outside. `dotnet user-secrets` removes even that temptation by keeping dev values out of the repo entirely.

## RBAC and least privilege

### Question 12: Why granting access is separated from managing resources

**See:** Section C intro and [wiki — role assignments and the two planes](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/Azure/Managed-Identity.md#roolimääritys-kuka-mikä-rooli-mihin--ja-kaksi-tasoa) ([🇬🇧](https://github.com/xamk-mire/Xamk-wiki/blob/main/Cloud%20technologies/eng/Azure/Managed-Identity.md#a-role-assignment-who-which-role-where--and-the-two-planes)).

Contributor can create, change and delete resources but cannot create role assignments; that needs Owner or User Access Administrator. The separation exists so that a compromised *resource manager* cannot become a *security administrator*: if the pipeline identity leaks, the attacker can wreck your resource group, but they cannot grant themselves (or a new principal) Owner on the subscription, read every Key Vault, or add their own account to the storage data plane. Privilege escalation is blunted at the boundary between "doing work" and "deciding who may do work" — which is why a human Owner runs section C once, and the robot never can.

### Question 13: Three kinds of "no"

**See:** Assignments 6 and 7, Step 16.

- **401 on the admin API** acts *before* damage: the request is refused and nothing changes. It protects data integrity against unauthenticated callers, instantly.
- **Http5xx alert** acts *during* damage: the app is already failing; the alert protects availability by getting a human to the incident within minutes.
- **Budget alert** acts *after* (or, with Forecasted, shortly *before*) damage: money is being or will be spent; it protects the wallet on a timescale of days.
Same transport (an e-mail or a status code), three different clocks and three different assets.

### Question 14: Identifiers, not secrets

**See:** Exercise 1 and Assignment 5 section F.

The client id, tenant id and subscription id are *names*: they say which identity and which subscription, but they prove nothing. An attacker holding all three can request a token from Entra only by presenting a GitHub OIDC token whose subject is `repo:xamk-ture/…:ref:refs/heads/main` — issued only to workflows running on that branch of that repository. Without controlling the repository they get `AADSTS700213`-style refusals and nothing else. What stops them from doing more is the federated credential's subject match, not secrecy of the ids.

## Design

### Question 15: API key vs. real user authentication

**See:** Step 9 and the summary.

One limitation the key cannot fix: there is **one key for everyone**, so you cannot tell admins apart, cannot revoke one person without rotating for all, and have no audit trail of *who* deleted an event. Entra ID user authentication gives per-user identity, MFA, revocation and logs for free. The key was still right for this course because the lesson is the *vault pattern* — a secret that exists once, read by identity, rotated without redeploy — and an OAuth flow with user accounts would cost a week of front-end and token-handling work that teaches something else.

---

## Worked examples for the written deliverables

### Step 17 — the RBAC table (staff run, `--include-inherited`)

| Principal | Type | Role | Scope | Why it exists |
|-----------|------|------|-------|---------------|
| The staff account | User | Owner | subscription (inherited) | Subscription owner — granted everything below |
| `id-github-cloud26-ture08` | ServicePrincipal (managed identity) | Contributor | resource group | Deploys resources (Assignment 5); cannot create role assignments |
| `app-cloud26-ture08-dev` | ServicePrincipal (managed identity) | Key Vault Secrets User | `kv-cloud26-ture08-dev` | Reads `AdminApiKey` through the Key Vault reference |
| The staff account | User | Key Vault Secrets Officer | `kv-cloud26-ture08-dev` | Sets and rotates the secret |
| `app-cloud26-ture08-dev` | ServicePrincipal | Storage Blob Data Contributor | `stcloud26ture08dev` | Uploads and reads posters without the account key (Exercise 2) |
| The staff account | User | Storage Blob Data Contributor | `stcloud26ture08dev` | Local development against the real container (Exercise 2) |

**Least-privilege verdict on the pipeline:** Contributor on the whole resource group is pragmatic — one role, one scope, every deploy works. Narrower: Contributor limited to the resource *types* the template contains (a custom role), or Website Contributor + DBforPostgreSQL contributor-type built-ins + Storage Account Contributor. The price: every new resource type in Bicep (Key Vault this week, Log Analytics last week) becomes a role-assignment change a human must make first, and the custom role needs maintaining. Reasonable for a team with a platform engineer; wrong for a one-person course project.

### Exercise 4 — threat model (staff example, trimmed)

| # | Attack path (AI's finding) | Verdict | Why / what it would take |
|---|----------------------------|---------|---------------------------|
| 1 | Admin API key leaks from a developer's terminal history or a script; attacker creates/deletes events | Real, worth fixing here | Rotate in Key Vault, no redeploy — and never paste the key into a file. Rate-limiting and per-user auth are the production answer |
| 2 | Public registration endpoint is unauthenticated: spam registrations fill every event (denial of capacity) | Real, out of scope | Needs rate limiting (App Service front door / API Management) and e-mail verification — a product feature, not a config change |
| 3 | PostgreSQL has a public endpoint with a firewall; a leaked Entra token from any trusted identity reaches it from the internet | Real, out of scope | Private endpoint + VNet integration removes the public path; costs money and a networking week |
| 4 | Pipeline identity (Contributor) compromised via a malicious PR | Real but bounded | Branch protection + required reviews on `main` is the control; the identity cannot grant roles, so escalation stops at the resource group |
| 5 | "Key Vault access policies may allow broad access" | Not applicable | The vault uses RBAC, not access policies; the only reader is the app's identity with Secrets User on this vault only — the AI assumed the legacy model |
