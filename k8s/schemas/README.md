# Vendored ClickHouse Kubernetes schemas

Strict schemas from `yannh/kubernetes-json-schema`, pinned to upstream commit
`d1c4696e4196b30341bd6831f1eaead0585ce936`.

Kubeconform resolves each schema using its documented
`{{.ResourceKind}}{{.KindSuffix}}.json` template. Schema filenames retain the
PascalCase resource kind used in Kubernetes manifests.

Included resources: ConfigMap/v1, Deployment/apps-v1, Namespace/v1,
PersistentVolumeClaim/v1 and Service/v1.
