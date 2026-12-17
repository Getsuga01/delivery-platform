output "kubeconfig_path" {
  description = "Path to the kubeconfig file for the created cluster"
  value       = "${var.kubeconfig_path}.${var.cluster_name}"
}

output "cluster_endpoint" {
  description = "Kubernetes API server endpoint"
  value       = var.enable_cloud_cluster ? "https://${var.cluster_name}.${var.region}.eks.amazonaws.com" : "https://127.0.0.1:6443"
}

output "cluster_name" {
  description = "Name of the created cluster"
  value       = var.cluster_name
}

output "platform_namespace" {
  description = "Platform system namespace name"
  value       = "platform-system"
}

output "monitoring_namespace" {
  description = "Monitoring namespace name"
  value       = "monitoring"
}

output "argocd_namespace" {
  description = "ArgoCD namespace name"
  value       = "argocd"
}

output "is_local_cluster" {
  description = "Whether this is a local kind cluster"
  value       = !var.enable_cloud_cluster
}