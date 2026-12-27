# Vendored ClickHouse Kubernetes schemas

These strict Kubernetes JSON schemas are vendored so CI validation remains deterministic when raw.githubusercontent.com is temporarily unavailable.

Source: `yannh/kubernetes-json-schema`
Pinned upstream commit: `d1c4696e4196b30341bd6831f1eaead0585ce936`
Upstream directory: `master-standalone-strict`

The ClickHouse manifest validation job uses only these local schemas with kubeconform `-strict`.
Included kinds: ConfigMap/v1, Deployment/apps-v1, Namespace/v1, PersistentVolumeClaim/v1, Service/v1.
