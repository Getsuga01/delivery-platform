terraform {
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
}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "null_resource" "kind_cluster" {
  count = var.enable_cloud_cluster ? 0 : 1

  triggers = {
    cluster_name = var.cluster_name
    version      = var.kubernetes_version
  }

  provisioner "local-exec" {
    command     = <<-EOT
      set -e
      if kind get clusters | grep -q "^${var.cluster_name}$"; then
        echo "Cluster ${var.cluster_name} already exists"
      else
        echo "Creating kind cluster ${var.cluster_name}..."
        kind create cluster --name ${var.cluster_name} --config - <<EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${var.cluster_name}
nodes:
- role: control-plane
  kubeadmConfigPatches:
  - |
    kind: InitConfiguration
    nodeRegistration:
      kubeletExtraArgs:
        node-labels: "ingress-ready=true"
  extraPortMappings:
  - containerPort: 80
    hostPort: 80
    protocol: TCP
  - containerPort: 443
    hostPort: 443
    protocol: TCP
${join("\n", formatlist("- role: worker\n  labels:\n    node-type: worker\n", range(var.node_count)))}
EOF
      fi
      kind get kubeconfig --name ${var.cluster_name} > ${var.kubeconfig_path}.${var.cluster_name}
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "null_resource" "cloud_cluster_stub" {
  count = var.enable_cloud_cluster ? 1 : 0

  triggers = {
    cluster_name   = var.cluster_name
    cloud_provider = var.cloud_provider
    region         = var.region
  }

  provisioner "local-exec" {
    command     = <<-EOT
      echo "Cloud cluster creation stub for ${var.cloud_provider} in ${var.region}"
      echo "Cluster name: ${var.cluster_name}"
      echo "Instance type: ${var.instance_type}"
      echo "Node count: ${var.node_count}"
      echo "This is a stub - implement actual cloud provider module (EKS/GKE/AKS) here"
      exit 1
    EOT
    interpreter = ["/bin/bash", "-c"]
  }
}

resource "kubernetes_namespace" "platform" {
  metadata {
    name = "platform-system"
    labels = {
      "app.kubernetes.io/name"       = "platform-system"
      "app.kubernetes.io/managed-by" = "terraform"
      "environment"                  = var.environment
    }
  }
}

resource "kubernetes_namespace" "monitoring" {
  metadata {
    name = "monitoring"
    labels = {
      "app.kubernetes.io/name"       = "monitoring"
      "app.kubernetes.io/managed-by" = "terraform"
      "environment"                  = var.environment
    }
  }
}

resource "kubernetes_namespace" "argocd" {
  metadata {
    name = "argocd"
    labels = {
      "app.kubernetes.io/name"       = "argocd"
      "app.kubernetes.io/managed-by" = "terraform"
      "environment"                  = var.environment
    }
  }
}