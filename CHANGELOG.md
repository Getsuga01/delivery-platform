# Changelog - Delivery Platform

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-12

### Added
- Terraform/OpenTofu modules for kind cluster provisioning
- Multi-environment (dev, staging) with variable-driven configuration
- Helm chart for sample application with dev/staging values
  - Deployment with resource limits/requests (OPA compliant)
  - Service, Ingress (staging), HPA (staging)
  - Security: non-root, dropped capabilities, read-only rootfs
- Observability stack Helm chart (umbrella)
  - OpenTelemetry Collector (Deployment + DaemonSet)
  - Prometheus (full scrape configs, ServiceMonitors, PodMonitors)
  - Grafana (pre-configured datasources, 2 provisioned dashboards)
  - Loki (single-binary, 168h retention)
  - Tempo (single-binary, 168h retention, OTLP/Zipkin receivers)
- ArgoCD GitOps manifests (3 applications)
  - sample-app-dev, sample-app-staging, observability
  - Automated sync, prune, self-heal
  - Ignore differences for replicas, secrets, PVCs
- OPA policy-as-code (3 policies)
  - require-limits: CPU/memory requests AND limits required
  - require-labels: `app.kubernetes.io/name` and `version` mandatory
  - deny-latest-tag: rejects `:latest` and untagged images
- Comprehensive policy test fixtures (20+ positive, 15+ negative cases)
- CI pipeline: fmt, validate, plan, policy check, Trivy, detect-secrets, kind E2E
- ADR-005: Self-managed observability stack vs managed services
- One-command E2E deployment script (`./tests/e2e/deploy-stack.sh dev`)

### Security
- No secrets in git; `.tfvars.example` and `.env.example` only
- SOPS/age recommended for secret encryption
- Policy-enforced: no `latest` tags, resource limits, required labels
- Trivy config scan in CI

### Observability
- Full OTel → Prometheus → Grafana pipeline
- Loki for logs, Tempo for traces
- Pre-configured Grafana dashboards
- ServiceMonitors/PodMonitors for auto-discovery

---

## [Unreleased]

### Planned
- Cloud provider modules (AWS EKS, GCP GKE, Azure AKS)
- Vault integration for secret management
- Policy: network policies, pod security standards
- ArgoCD ApplicationSet for multi-cluster
- GitOps promotion pipeline (dev → staging → prod)
- Cost estimation with Infracost
- Drift detection scheduled jobs