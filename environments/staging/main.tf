terraform {
  required_version = ">= 1.9.0"

  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.35"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.16"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "local" {
    path = "terraform.tfstate"
  }
}

variable "kubeconfig_path" {
  description = "Path to kubeconfig file"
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
}

variable "region" {
  description = "Region for cloud resources"
  type        = string
  default     = "local"
}

provider "kubernetes" {
  config_path = var.kubeconfig_path
}

provider "helm" {
  kubernetes {
    config_path = var.kubeconfig_path
  }
}

module "k8s_cluster" {
  source = "../../modules/k8s-cluster"

  cluster_name         = "delivery-platform-staging"
  kubeconfig_path      = var.kubeconfig_path
  enable_cloud_cluster = var.enable_cloud_cluster
  cloud_provider       = var.cloud_provider
  region               = var.region
  instance_type        = "t3.medium"
  node_count           = 2
  kubernetes_version   = "1.29"
  environment          = "staging"
}

output "kubeconfig_path" {
  description = "Path to the kubeconfig file"
  value       = module.k8s_cluster.kubeconfig_path
}

output "cluster_endpoint" {
  description = "Cluster API endpoint"
  value       = module.k8s_cluster.cluster_endpoint
}

output "cluster_name" {
  description = "Cluster name"
  value       = module.k8s_cluster.cluster_name
}