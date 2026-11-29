resource "kubernetes_namespace_v1" "fitflow" {
  metadata {
    name = var.namespace
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
      "app.kubernetes.io/part-of"    = "fitflow"
    }
  }
}
