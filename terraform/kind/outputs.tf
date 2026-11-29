output "namespace" {
  description = "FitFlow Kubernetes namespace"
  value       = kubernetes_namespace_v1.fitflow.metadata[0].name
}

output "kube_context" {
  description = "Kubernetes context used for plan"
  value       = var.kube_context
}
