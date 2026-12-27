#!/usr/bin/env bash
set -euo pipefail

namespace="${CLICKHOUSE_NAMESPACE:-fitflow-analytics}"
secret_name="${CLICKHOUSE_SECRET_NAME:-clickhouse-secret}"
clickhouse_user="${CLICKHOUSE_USER:-fitflow_analytics}"

command -v kubectl >/dev/null 2>&1 || {
  echo "kubectl is required" >&2
  exit 1
}
command -v openssl >/dev/null 2>&1 || {
  echo "openssl is required" >&2
  exit 1
}

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kubectl apply -f "$repo_root/k8s/clickhouse/namespace.yaml"

if kubectl get secret "$secret_name" --namespace "$namespace" >/dev/null 2>&1; then
  echo "Secret $secret_name already exists in namespace $namespace; refusing to replace it." >&2
  echo "Use your approved secret manager and rotation procedure for credential changes." >&2
  exit 1
fi

umask 077
password_file="$(mktemp)"
trap 'rm -f "$password_file"' EXIT
openssl rand -hex 32 | tr -d '\n' > "$password_file"
chmod 600 "$password_file"

kubectl create secret generic "$secret_name" \
  --namespace "$namespace" \
  --from-literal="CLICKHOUSE_USER=$clickhouse_user" \
  --from-file="CLICKHOUSE_PASSWORD=$password_file" \
  --dry-run=client \
  --output=yaml |
  kubectl apply --filename=-

echo "Created $secret_name in namespace $namespace. The password was not printed or written to the repository."
