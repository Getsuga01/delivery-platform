variable "cluster_name" {
  description = "Name of the kind cluster"
  type        = string
  default     = "delivery-platform"
}

variable "kubeconfig_path" {
  description = "Path to write kubeconfig"
  type        = string
  default     = "~/.kube/config"
}

variable "enable_cloud_cluster" {
  description = "Whether to create a cloud cluster (EKS/GKE/AKS) instead of kind"
  type        = bool
  default     = false
}

variable "cloud_provider" {
  description = "Cloud provider for managed cluster (aws, gcp, azure)"
  type        = string
  default     = ""
  validation {
    condition     = contains(["", "aws", "gcp", "azure"], var.cloud_provider)
    error_message = "cloud_provider must be one of: aws, gcp, azure, or empty string"
  }
}

variable "region" {
  description = "Region for cloud resources"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Instance type for worker nodes"
  type        = string
  default     = "t3.medium"
}

variable "node_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 2
  validation {
    condition     = var.node_count >= 1 && var.node_count <= 10
    error_message = "node_count must be between 1 and 10"
  }
}

variable "kubernetes_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.29"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod"
  }
}