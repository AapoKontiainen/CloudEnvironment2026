-- =============================================================
-- Model solution — Guided section C, Steps 6-7.
-- Run inside psql, connected to the AZURE server as the Entra
-- admin (token in PGPASSWORD — see setup-security.ps1 output).
--
-- Replace app-cloud26-<your-name>-dev with YOUR App Service name.
-- The principal name must match the App Service name exactly:
-- that is how Azure maps the database role to the managed identity.
-- =============================================================

-- In the 'postgres' maintenance database:
-- creates a database role backed by the app's managed identity
-- (false, false = not an admin, not MFA-bound)
select * from pgaadauth_create_principal('app-cloud26-<your-name>-dev', false, false);

-- Switch to the application database:
\c campusevents

-- Least privilege: read/write rows, create tables (EnsureCreated on a
-- fresh database) — but no DROP DATABASE, no role management.
-- Quotes are required: the role name contains hyphens.
GRANT USAGE, CREATE ON SCHEMA public TO "app-cloud26-<your-name>-dev";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO "app-cloud26-<your-name>-dev";

\q
