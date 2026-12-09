# Assignment 8 — What to return and theory

## What to return

**All returns go to the Learn platform.** Submit only the screenshots, written notes and links below. Do not upload code or Bicep files.

Theory questions further down this file are **not submitted**. They are training for the exam, and they are useful knowledge in the software industry. Write your own answers first — you will be asked why a connection string without a password is safe to show, and why the pipeline's Contributor role cannot grant access. Example answers are in [example-answers.md](example-answers.md) — use them to check yourself, not as a copy-paste.

**The expand (section B)**

- [ ] Screenshot: the expand PR's what-if — identity + authConfig modifications, vault creation, nothing deleted (Step 4)

**The access session (section C)**

- [ ] Screenshot: `psql` connected with a token — the prompt after Step 6, no password used
- [ ] Screenshot: the `pgaadauth_create_principal` result and your GRANT statements (Step 7)

**The proof (section E)**

- [ ] Screenshot: app settings list with the **passwordless connection string** visible (Step 15)
- [ ] Screenshot: the green Key Vault reference in Environment variables (Step 15)
- [ ] **Link:** your app's `/health` URL — Healthy over an identity-authenticated database connection
- [ ] Screenshot: the 401 / 201 / 204 trio from the locked-door demo (Step 16)
- [ ] In your answers document: the RBAC table with every row explained + your least-privilege verdict on the pipeline (Step 17)

**Exercises**

- [ ] Exercise 1: the what-if for `passwordAuth: 'Disabled'` and the GitHub secrets list afterwards (`gh secret list` or the Settings page)
- [ ] Exercise 2: a poster uploading and rendering with **no `AccountKey=` in the app settings list** (show the list)
- [ ] Exercise 3: the new tests green in CI
- [ ] Exercise 4: in your answers document — the threat model with your verdict per finding

Written work that is not a screenshot (RBAC table, threat model) goes in your Learn answers document.

---

# Theory questions

Answer in your own words. Short answers are fine (2–5 sentences), but they must show you understand the *why*, not just the *what*.

## Identity vs. secrets

1. Explain why a leaked managed-identity *token* is a much smaller problem than a leaked database *password*. Name at least three properties of the token that limit the damage.

2. Walk through the secret hierarchy (hardcoded → repo config → env var/GitHub secret → Key Vault → no secret). For each level, name one attack or accident the *next* level up prevents.

3. `DefaultAzureCredential` made the same code work in App Service and on a laptop. Explain the mechanism: what does it actually try, in what situations does each option win, and why is "same code everywhere" a security feature rather than just a convenience?

4. System-assigned vs. user-assigned managed identity: which did we use, why was it the right fit, and describe one concrete scenario where user-assigned would be the better choice.

## Passwordless PostgreSQL

5. The final connection string (`Host=...;Database=...;Username=app-...;Ssl Mode=Require`) was described as safe to "paste on a billboard". Is that literally true? What *does* an attacker gain from it, and what stops them from using it?

6. Explain the role of `UsePeriodicPasswordProvider`. What would happen — and roughly when — if the app fetched one token at startup and used it as a static password?

7. The cutover used an expand–contract pattern: enable Entra auth alongside passwords first, switch the app second, disable passwords last (Exercise 1). Explain what could have gone wrong with a single-step "flip everything at once" deployment, and how the staged order limits each step's blast radius.

8. The app's database role can `SELECT/INSERT/UPDATE/DELETE` and create tables — but not drop the database or manage roles. Describe a concrete incident where this difference between the app role and `campusadmin` changes the outcome.

## Key Vault

9. Bicep created the vault but deliberately not the secret's value. Explain the rule "secret values do not belong in IaC": name the three places a templated secret value would leak into.

10. Explain how a Key Vault reference works end to end: who fetches the secret, with what identity, under which permission, and what the application code sees. Why does rotating the secret require no redeploy?

11. Your local `appsettings.Development.json` contains `"AdminApiKey": "local-dev-key"`. Make the honest security argument for why this is acceptable — and state the condition under which it would stop being acceptable.

## RBAC and least privilege

12. The pipeline's Contributor role cannot create role assignments, so you had to grant Key Vault access yourself as Owner. Explain why "granting access" is deliberately separated from "managing resources", and describe an attack that this separation blunts.

13. The Http5xx alert (Assignment 6), the budget alert (Assignments 1/7), and now a 401 on the admin API are all "the system said no/said something is wrong". Pick two of the three and explain how they differ in *what they protect* and *when they act* (before, during, or after damage).

14. After Exercise 1, GitHub holds only `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, and `AZURE_SUBSCRIPTION_ID`. Why are these classified as identifiers rather than secrets — what can an attacker who steals all three actually do, and what stops them from doing more?

## Design

15. The course locked admin operations with an API key instead of real user authentication (Entra ID with user accounts, OAuth flows). State one concrete limitation of the API key approach that user authentication would fix, and one reason the API key was still the right call *for this course*.
