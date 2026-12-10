# ClickHouse credentials

The Kubernetes Secret is intentionally **not committed**. The old manifest contained a known password and has been removed.

## Bootstrap

Create the Namespace and a fresh, random ClickHouse password in the active Kubernetes context:

```bash
bash scripts/provision-clickhouse-secret.sh
```

The script:
- refuses to overwrite an existing Secret;
- generates a 256-bit random password with OpenSSL;
- passes the password to `kubectl` through a temporary mode-600 file;
- removes that temporary file on exit;
- does not print or commit the password.

The default Secret is `clickhouse-secret` in namespace `fitflow-analytics`. The ClickHouse server and analytics pipeline read their credentials from that Secret.

For staging and production, provision the same Secret name using the platform's approved secret manager / external-secrets integration instead of this local bootstrap script. Do not export a Secret manifest containing the real value, commit generated YAML, or put the password in command-line arguments or shell history.

## Rotation

Do not simply replace the Kubernetes Secret while ClickHouse is already initialized: the password configured inside the persisted ClickHouse data must also be rotated. Use an approved ClickHouse user-rotation procedure, update the Kubernetes Secret atomically, then restart the server and pipeline and verify connectivity.
