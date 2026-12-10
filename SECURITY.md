# Security and release policy

## Secrets

- Never commit passwords, API keys, signing keys, SMTP credentials, or Kubernetes Secret values.
- Provision production values out of band through the deployment platform's secret manager or Kubernetes Secrets.
- The production deployment must provide independent values for `JWT_SECRET`, `INTERNAL_GATEWAY_SECRET`, database credentials, SMTP credentials, and any enabled external API keys.
- Local Compose credentials and CI placeholders are not production credentials. Generate unique values for each environment.
- Rotate any credential that has ever appeared in Git history. Do not treat removing it from the current file as revocation.

## Historical credential requiring action

Gitleaks identifies one historical generic API-key finding in `Training_Notification/src/main/resources/application.properties`, commit `48e669253fcb621b8636e030488566de21145f8e`, line 32. The finding is associated with the historical Gmail SMTP credential. The project owner reports that this credential has been revoked; revocation has not been independently verified here. The finding remains because the credential is still present in published Git history.

Before production release:
1. Retain evidence that the old Gmail App Password is revoked and confirm it is invalid.
2. Create a new App Password only if SMTP is required, and provision it as `SPRING_MAIL_PASSWORD` in the production secret store.
3. Keep the historical Gitleaks finding visible; revocation does not remove the Git-history exposure. Do not allowlist this finding or weaken history scanning. A history rewrite requires a separately approved, coordinated operation because it changes published Git history.

## Historical local Terraform default

The full-history FitFlow scan identifies the former PostgreSQL admin-password sample `fitflow-local` in `terraform/variables.tf`, commit `094a1b4dd2635ab56a9c0b06daf986775bd73fa0`, line 68. In that commit the database configuration was explicitly marked `local = true` with `host = "localhost"` and `region = "local"`. The current Terraform configuration in PR #4 removes the password from the default object and requires a separate, non-null `sensitive` `postgres_admin_password` input of at least 32 characters. Only this exact historical fingerprint is allowlisted; no Gitleaks rule or path is broadly suppressed. This source context indicates a local sample value, but does not prove where it may have been used. Rotate it immediately if it was ever applied to a shared, staging, or production database. A complete history rewrite requires a separately approved, coordinated operation and is outside this PR.

## Historical test-only literals

The full-history Gitleaks gate uses exact finding fingerprints in `.gitleaksignore` only for reviewed historical non-production literals and test placeholders. The Terraform entry is restricted to commit `094a1b4dd2635ab56a9c0b06daf986775bd73fa0`, file `terraform/variables.tf`, rule `hashicorp-tf-password`, line 68. It does not suppress the rule for any current file or other commit. Do not reuse the old local value; rotate it if it was ever used outside an isolated local environment. Removing the historical match requires a separately approved coordinated history rewrite and is not part of this PR.

## Runtime hardening

- Deploy only immutable commit revisions recorded in `runtime-manifest.json`.
- Production database and application secrets must be injected from Kubernetes Secrets; no application property may provide a usable default password.
- Workloads must run as non-root, use read-only root filesystems where supported, drop Linux capabilities, disable privilege escalation, and avoid automatic ServiceAccount token mounting unless a workload explicitly needs the token.
- Expose only required Actuator endpoints; health details and environment/configuration endpoints must not be public.
- Kafka JSON deserialization must use explicit trusted package allowlists, never `*`.

## CI security gates

- Gitleaks scans full Git history.
- `.gitleaksignore` contains exact fingerprints only for verified CI test placeholders, public pinned commit IDs, retired Helm sample placeholders, and the one documented historical local Terraform sample described above. It does not suppress Gitleaks rules or active source findings.
- Trivy 0.77.0 scans source, dependencies, secrets, and infrastructure configuration; HIGH and CRITICAL findings fail the gate.
- CodeQL analyzes Java code.
- The hosted FitFlow pipeline checks dependency trees for eight backend services, sequentially builds the E2E Compose set, generates CycloneDX SBOMs for its six application/frontend images, and scans those images for HIGH and CRITICAL vulnerabilities.
- A green source scan does not replace credential revocation, runtime verification, or deployment-side secret provisioning.

## Release gate

Do not deploy while any required CI/security check is failing or pending, while a historical credential remains active, or while any runtime image has an unresolved HIGH/CRITICAL finding. No branch in this workflow is merged automatically.
