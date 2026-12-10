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

The full-history FitFlow scan also detects the former local PostgreSQL admin-password default in `terraform/variables.tf`, commit `094a1b4dd2635ab56a9c0b06daf986775bd73fa0`, line 68. The active PR #4 removes that default and requires a separate sensitive `postgres_admin_password` input with a minimum length. The historical finding is not ignored: there is no independent evidence that the old value was never used, and Git history has not been rewritten. Rotate the local database credential if it was used; keep this finding visible until the owner confirms the exposure is resolved.

## Historical test-only literals

The full-history Gitleaks gate uses exact finding fingerprints in `.gitleaksignore` for confirmed non-production values only: ephemeral CI placeholders and the historical local Terraform PostgreSQL default `fitflow-local`. These entries are path/commit/rule-specific, not broad rule suppressions. The current Terraform configuration no longer provides a PostgreSQL password default and requires an externally supplied sensitive variable. The historical literal remains in Git history; if it was ever used outside isolated local testing, rotate it. Removing all historical matches requires a separately approved coordinated history rewrite and is not part of this PR.

## Runtime hardening

- Deploy only immutable commit revisions recorded in `runtime-manifest.json`.
- Production database and application secrets must be injected from Kubernetes Secrets; no application property may provide a usable default password.
- Workloads must run as non-root, use read-only root filesystems where supported, drop Linux capabilities, disable privilege escalation, and avoid automatic ServiceAccount token mounting unless a workload explicitly needs the token.
- Expose only required Actuator endpoints; health details and environment/configuration endpoints must not be public.
- Kafka JSON deserialization must use explicit trusted package allowlists, never `*`.

## CI security gates

- Gitleaks scans full Git history.
- `.gitleaksignore` contains exact fingerprints only for verified CI test placeholders, public pinned commit IDs, and retired Helm sample placeholders. It does not ignore the historical Terraform password finding or the historical SMTP credential.
- Trivy 0.77.0 scans source, dependencies, secrets, and infrastructure configuration; HIGH and CRITICAL findings fail the gate.
- CodeQL analyzes Java code.
- The hosted FitFlow pipeline checks dependency trees for eight backend services, sequentially builds the E2E Compose set, generates CycloneDX SBOMs for its six application/frontend images, and scans those images for HIGH and CRITICAL vulnerabilities.
- A green source scan does not replace credential revocation, runtime verification, or deployment-side secret provisioning.

## Release gate

Do not deploy while any required CI/security check is failing or pending, while a historical credential remains active, or while any runtime image has an unresolved HIGH/CRITICAL finding. No branch in this workflow is merged automatically.
