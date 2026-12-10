# Security and release policy

## Secrets

- Never commit passwords, API keys, signing keys, SMTP credentials, or Kubernetes Secret values.
- Provision production values out of band through the deployment platform's secret manager or Kubernetes Secrets.
- The production deployment must provide independent values for `JWT_SECRET`, `INTERNAL_GATEWAY_SECRET`, database credentials, SMTP credentials, and any enabled external API keys.
- Local Compose credentials and CI placeholders are not production credentials. Generate unique values for each environment.
- Rotate any credential that has ever appeared in Git history. Do not treat removing it from the current file as revocation.

## Historical credential requiring action

Gitleaks identifies one historical generic API-key finding in `Training_Notification/src/main/resources/application.properties`, commit `48e669253fcb621b8636e030488566de21145f8e`, line 32. The finding is associated with the historical Gmail SMTP credential.

Before production release:
1. Revoke the exposed Gmail App Password in the Google Account that issued it.
2. Create a new App Password and provision it only as `SPRING_MAIL_PASSWORD` in the production secret store.
3. Confirm the old credential is invalid.
4. Keep the Gitleaks finding visible until the credential is revoked. Do not add a broad allowlist or weaken history scanning. A history rewrite requires a separately approved, coordinated operation because it changes published Git history.

## Runtime hardening

- Deploy only immutable commit revisions recorded in `runtime-manifest.json`.
- Production database and application secrets must be injected from Kubernetes Secrets; no application property may provide a usable default password.
- Workloads must run as non-root, use read-only root filesystems where supported, drop Linux capabilities, disable privilege escalation, and avoid automatic ServiceAccount token mounting unless a workload explicitly needs the token.
- Expose only required Actuator endpoints; health details and environment/configuration endpoints must not be public.
- Kafka JSON deserialization must use explicit trusted package allowlists, never `*`.

## CI security gates

- Gitleaks scans full Git history.
- Trivy 0.77.0 scans source, dependencies, secrets, and infrastructure configuration; HIGH and CRITICAL findings fail the gate.
- CodeQL analyzes Java code.
- The hosted FitFlow pipeline builds all eight backend images plus the Recommendation frontend sequentially, generates CycloneDX SBOMs, and scans images for HIGH and CRITICAL vulnerabilities.
- A green source scan does not replace credential revocation, runtime verification, or deployment-side secret provisioning.

## Release gate

Do not deploy while any required CI/security check is failing or pending, while a historical credential remains active, or while any runtime image has an unresolved HIGH/CRITICAL finding. No branch in this workflow is merged automatically.
