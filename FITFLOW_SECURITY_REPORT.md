# FitFlow — security report

## Historical SMTP finding

`src/main/resources/application.properties` in commit
`48e669253fcb621b8636e030488566de21145f8e` is associated with a Gmail SMTP
password/app-password finding. The current file is environment-bound.

No secret value is documented or used. Credential-owner action is required:
revoke/reset the historical SMTP credential and update runtime secrets.

## Open Telegram finding

A separate open `telegram_bot_token` secret finding exists. It requires
owner verification and token revocation if active.

## Container and dependency gates

Trivy, Gitleaks and CodeQL remain mandatory. No security gate may be disabled
or weakened to achieve a green CI run.
