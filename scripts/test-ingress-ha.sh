#!/usr/bin/env bash
set -euo pipefail

chart_version="2.9.2"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

helm pull oci://ghcr.io/nginx/charts/nginx-ingress \
  --version "$chart_version" --untar --untardir "$tmp"
chart="$tmp/nginx-ingress"

helm lint "$chart" --values k8s/ingress-ha/values.yaml
helm template fitflow-ingress "$chart" \
  --namespace nginx-ingress \
  --values k8s/ingress-ha/values.yaml > "$tmp/rendered.yaml"

grep -q 'kind: Deployment' "$tmp/rendered.yaml"
grep -q 'kind: Service' "$tmp/rendered.yaml"
grep -q 'type: LoadBalancer' "$tmp/rendered.yaml"
grep -q 'externalTrafficPolicy: Local' "$tmp/rendered.yaml"
grep -q 'kind: HorizontalPodAutoscaler' "$tmp/rendered.yaml"
grep -q 'minReplicas: 3' "$tmp/rendered.yaml"
grep -q 'maxReplicas: 10' "$tmp/rendered.yaml"
grep -q 'kind: PodDisruptionBudget' "$tmp/rendered.yaml"
grep -q 'minAvailable: 2' "$tmp/rendered.yaml"
grep -q 'topology.kubernetes.io/zone' "$tmp/rendered.yaml"
grep -q 'kubernetes.io/hostname' "$tmp/rendered.yaml"

echo "Ingress HA validation passed: official chart lint/render, LoadBalancer Service, 3-10 replicas, PDB, topology spread and anti-affinity."
