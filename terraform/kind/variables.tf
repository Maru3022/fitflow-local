variable "kubeconfig" {
  description = "Path to kubeconfig"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Kubernetes context for FitFlow kind cluster"
  type        = string
  default     = "kind-fitflow-completion"
}

variable "namespace" {
  description = "FitFlow namespace"
  type        = string
  default     = "fitflow"
}
