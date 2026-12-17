# Delivery Platform — Infrastructure as Code

Infrastructure-as-code and GitOps platform for deploying and operating applications on Kubernetes. Designed for local development with **kind** (no cloud account required), with optional cloud provider support gated behind environment variables.

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                      GitHub Actions CI                          │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌────────────────┐  │
│  │ tofu fmt │  │ tofu     │  │ trivy    │  │ detect-secrets │  │
│  │ validate │  │ plan     │  │ config   │  │ scan           │  │
│  └──────────┘  └──────────┘  └──────────┘  └────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Terraform (OpenTofu)                       │
│  ┌─────────────────────┐    ┌─────────────────────────────┐   │
│  │ environments/dev    │    │ environments/staging        │   │
│  │  - 1 worker node    │    │  - 2 worker nodes           │   │
│  │  - t3.small         │    │  - t3.medium                │   │
│  └─────────────────────┘    └─────────────────────────────┘   │
│                              │                                 │
│                              ▼                                 │
│  ┌─────────────────────────────────────────────────────────┐  │
│  │ modules/k8s-cluster                                     │  │
│  │  - kind cluster (local) OR cloud cluster stub (EKS/GKE) │  │
│  │  - Namespaces: platform-system, monitoring, argocd      │  │
│  │  - Outputs: kubeconfig, cluster endpoint                │  │
│  └─────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Kubernetes (kind)                          │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐             │
│  │ sample-app  │  │observability│  │   ArgoCD    │             │
│  │ (Helm)      │  │   stack     │  │ (GitOps)    │             │
│  └─────────────┘  └─────────────┘  └─────────────┘             │
└─────────────────────────────────────────────────────────────────┘
```

### Component Details

| Component | Technology | Purpose |
|-----------|------------|---------|
| **Cluster** | kind (local) / EKS/GKE/AKS (cloud stub) | Kubernetes runtime |
| **IaC** | OpenTofu (Terraform) | Cluster + namespace provisioning |
| **GitOps** | ArgoCD | Continuous deployment |
| **Packaging** | Helm 3 | Application + observability charts |
| **Policy** | OPA/Conftest | Admission control (limits, labels, image tags) |
| **Metrics** | Prometheus + kube-state-metrics + node-exporter | Metrics collection & querying |
| **Logs** | Loki (SingleBinary) | Log aggregation |
| **Traces** | Tempo (SingleBinary) | Distributed tracing |
| **Collection** | OpenTelemetry Collector (DaemonSet + Deployment) | Telemetry pipeline |
| **Visualization** | Grafana | Dashboards, alerting, data source unification |
| **Sample App** | nginx (Helm chart) | Workload for testing |

---

## Quick Start (Local Development)

### Prerequisites

- [OpenTofu](https://opentofu.org/docs/intro/install/) >= 1.9.0
- [Docker](https://docs.docker.com/get-docker/) (for kind)
- [kind](https://kind.sigs.k8s.io/docs/user/quick-start/) >= 0.24.0
- [kubectl](https://kubernetes.io/docs/tasks/tools/) >= 1.29
- [Helm](https://helm.sh/docs/intro/install/) >= 3.15
- [conftest](https://www.conftest.dev/install/) >= 0.52.0 (for policy testing)

### One-Command Deployment (Recommended)

```bash
# From repository root
cd delivery-platform
./tests/e2e/deploy-stack.sh dev
```

This script:
1. Creates a kind cluster (`delivery-platform-dev`)
2. Applies Terraform Kubernetes configuration (namespaces)
3. Installs observability stack (OTel, Prometheus, Grafana, Loki, Tempo)
4. Installs sample-app
5. Deploys ArgoCD applications
6. Waits for rollouts
7. Runs smoke tests (verifies sample-app, Prometheus, Grafana, Tempo, Loki)

**Expected runtime:** 5-10 minutes on first run (image pulls), 2-3 minutes subsequent runs.

### Manual Step-by-Step Deployment

#### 1. Create Local Cluster

```bash
cd delivery-platform/environments/dev
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars if needed (defaults work for local kind)

tofu init
tofu plan
tofu apply
```

This creates a kind cluster named `delivery-platform-dev` with:
- 1 control-plane node + 1 worker node (configurable via `node_count`)
- Port mappings for ingress (80, 443), Grafana (3000), Prometheus (9090), Tempo (3200), Loki (3100), OTel (4317/4318)
- Namespaces: `platform-system`, `monitoring`, `argocd`
- Kubeconfig at `~/.kube/config.delivery-platform-dev`

#### 2. Verify Cluster

```bash
export KUBECONFIG=~/.kube/config.delivery-platform-dev
kubectl cluster-info
kubectl get nodes
kubectl get namespaces
```

#### 3. Deploy Observability Stack

```bash
cd delivery-platform/charts/observability
helm install observability . -n monitoring --create-namespace \
  --wait --timeout 10m \
  --kube-context kind-delivery-platform-dev
```

#### 4. Deploy Sample Application

```bash
cd delivery-platform/charts/sample-app
helm install sample-app . -n sample-app-dev --create-namespace \
  --wait --timeout 5m \
  --kube-context kind-delivery-platform-dev \
  -f values.yaml -f values-dev.yaml
```

#### 5. Deploy ArgoCD (Optional)

```bash
# Install ArgoCD
kubectl create namespace argocd --context kind-delivery-platform-dev
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml \
  --context kind-delivery-platform-dev

# Wait for ArgoCD
kubectl wait --for=condition=available deployment/argocd-server -n argocd \
  --context kind-delivery-platform-dev --timeout=300s

# Apply ArgoCD Applications
kubectl apply -f delivery-platform/argocd/applications/observability.yaml \
  --context kind-delivery-platform-dev
kubectl apply -f delivery-platform/argocd/applications/sample-app-dev.yaml \
  --context kind-delivery-platform-dev
```

---

## Accessing Dashboards (Port Forward Commands)

Run these in separate terminals. All commands assume `export KUBECONFIG=~/.kube/config.delivery-platform-dev`.

| Service | Port Forward Command | URL | Credentials |
|---------|---------------------|-----|-------------|
| **Grafana** | `kubectl port-forward -n monitoring svc/grafana 3000:3000` | http://localhost:3000 | admin / admin |
| **Prometheus** | `kubectl port-forward -n monitoring svc/prometheus 9090:9090` | http://localhost:9090 | — |
| **Tempo** | `kubectl port-forward -n monitoring svc/tempo 3200:3200` | http://localhost:3200 | — |
| **Loki** | `kubectl port-forward -n monitoring svc/loki 3100:3100` | http://localhost:3100 | — |
| **Sample App** | `kubectl port-forward -n sample-app-dev svc/sample-app 8080:80` | http://localhost:8080 | — |
| **ArgoCD** | `kubectl port-forward -n argocd svc/argocd-server 8080:443` | https://localhost:8080 | admin / (see below) |

### ArgoCD Admin Password

```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d && echo
```

### Grafana Pre-provisioned Dashboards

After accessing Grafana (http://localhost:3000), navigate to **Dashboards → General** to find:

1. **Delivery Platform Overview** — Request rate, error rate, latency (p95), active traces, log volume, pod restarts
2. **Kubernetes Cluster** — Cluster CPU/memory usage, pod status

Data sources are pre-configured:
- **Prometheus** (default) → `http://prometheus-server:80`
- **Loki** → `http://loki:3100`
- **Tempo** → `http://tempo:3200`

---

## Environment Configuration

### Development (`environments/dev`)

| Setting | Value |
|---------|-------|
| Cluster Name | `delivery-platform-dev` |
| Worker Nodes | 1 |
| Instance Type | `t3.small` (cloud) |
| Kubernetes | 1.29 |
| Sample App Replicas | 1 |
| Observability Resources | Small (dev-sized) |

### Staging (`environments/staging`)

| Setting | Value |
|---------|-------|
| Cluster Name | `delivery-platform-staging` |
| Worker Nodes | 2 |
| Instance Type | `t3.medium` (cloud) |
| Kubernetes | 1.29 |
| Sample App Replicas | 2 |
| Observability Resources | Medium (staging-sized) |

### Deploy to Staging

```bash
# One-command
./tests/e2e/deploy-stack.sh staging

# Or manual
cd delivery-platform/environments/staging
cp terraform.tfvars.example terraform.tfvars
tofu init && tofu apply

# Then deploy charts with staging values
helm install sample-app charts/sample-app -n sample-app-staging \
  -f values.yaml -f values-staging.yaml
```

---

## Cloud Provider (Optional)

Set `ENABLE_CLOUD_CLUSTER=true` and configure:

```bash
# AWS EKS
export ENABLE_CLOUD_CLUSTER=true
export CLOUD_PROVIDER=aws
export AWS_REGION=us-east-1

# GCP GKE
export ENABLE_CLOUD_CLUSTER=true
export CLOUD_PROVIDER=gcp
export GCP_PROJECT_ID=my-project

# Azure AKS
export ENABLE_CLOUD_CLUSTER=true
export CLOUD_PROVIDER=azure
export AZURE_SUBSCRIPTION_ID=xxxx
```

> **Note:** Cloud cluster creation is a stub in `modules/k8s-cluster/main.tf`. Implement actual provider modules (EKS/GKE/AKS) for production use. The local kind cluster is the default and requires no cloud credentials.

---

## Adding a New Application

### 1. Create Helm Chart

```bash
# Scaffold new chart
helm create charts/my-app
# Edit Chart.yaml, values.yaml, templates/
# Add required labels for OPA policies:
#   app.kubernetes.io/name: my-app
#   app.kubernetes.io/version: "1.0.0"
#   app.kubernetes.io/component: backend|frontend|database|etc
#   app.kubernetes.io/part-of: delivery-platform
#   app.kubernetes.io/managed-by: Helm
# Ensure all containers have resources.requests and resources.limits
```

### 2. Add Environment Values

```bash
# Create environment-specific overrides
cp charts/my-app/values.yaml charts/my-app/values-dev.yaml
cp charts/my-app/values.yaml charts/my-app/values-staging.yaml
# Edit replicaCount, resources, image.tag per environment
```

### 3. Test Policy Compliance

```bash
# Render and test with conftest
helm template my-app charts/my-app -f charts/my-app/values.yaml -f charts/my-app/values-dev.yaml | conftest test -p policies -
```

### 4. Add ArgoCD Application

```yaml
# argocd/applications/my-app-dev.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-app-dev
  namespace: argocd
  labels:
    app.kubernetes.io/name: my-app
    app.kubernetes.io/part-of: delivery-platform
    app.kubernetes.io/managed-by: ArgoCD
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: https://github.com/example/delivery-platform.git
    targetRevision: main
    path: charts/my-app
    helm:
      valueFiles:
        - values.yaml
        - values-dev.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: my-app-dev
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### 5. Deploy via ArgoCD or Helm

```bash
# Via ArgoCD (GitOps)
kubectl apply -f argocd/applications/my-app-dev.yaml

# Or directly via Helm (for quick iteration)
helm upgrade --install my-app charts/my-app -n my-app-dev \
  -f values.yaml -f values-dev.yaml
```

---

## Policy Examples (OPA/Conftest)

The `policies/` directory contains three policies enforced in CI:

### 1. Require Resource Limits (`require-limits.rego`)

**Rule:** All containers (including initContainers) in Deployments, StatefulSets, DaemonSets, CronJobs, Jobs must have CPU and memory requests **and** limits.

```bash
# Test locally
helm template test charts/sample-app -f charts/sample-app/values-dev.yaml | conftest test -p policies -
```

**Violation example:**
```yaml
resources:
  requests:
    cpu: "10m"
    memory: "16Mi"
  # Missing limits! → FAIL
```

### 2. Require Labels (`require-labels.rego`)

**Rule:** All Kubernetes resources (Deployment, StatefulSet, DaemonSet, Service, ConfigMap, Secret, Ingress, CronJob, Job, HPA, PDB) must have:
- `app.kubernetes.io/name`
- `app.kubernetes.io/version`

Both on the resource metadata **and** on the pod template (for workload resources).

### 3. Deny Latest Tag (`deny-latest-tag.rego`)

**Rule:** Container images must not use `:latest` tag or have no tag. Digest references (`@sha256:...`) are allowed (immutable).

```yaml
image: nginx:latest      # FAIL
image: nginx             # FAIL (no tag)
image: nginx:1.25        # PASS
image: nginx@sha256:...  # PASS (digest)
```

### Running Policy Checks

```bash
# All charts
./tests/policy/policy-test.sh

# Specific chart
helm template test charts/sample-app -f charts/sample-app/values-dev.yaml | conftest test -p policies -

# With kubeconftest (dry-run server-side validation)
helm template test charts/sample-app -f charts/sample-app/values-dev.yaml | kubeconftest -
```

---

## CI/CD Pipeline

The GitHub Actions workflow (`.github/workflows/ci.yml`) runs on every push/PR:

1. **Lint & Validate** — `tofu fmt -check`, `tofu validate`, `helm lint`, `conftest test`
2. **Terraform Plan** — Generates plans for dev and staging environments
3. **Security Scan** — `trivy config` scan, `detect-secrets` baseline check
4. **Kind E2E** — Creates kind cluster, deploys test workload, verifies connectivity
5. **Notify** — Aggregates results, fails if any job failed

### Running CI Locally

```bash
# Format check
tofu fmt -check -recursive

# Validate all environments
for env in dev staging; do
  cd delivery-platform/environments/$env
  tofu init -backend=false
  tofu validate
  cd ../..
done

# Helm lint
for chart in delivery-platform/charts/*/; do
  helm lint "$chart"
done

# Policy tests
./delivery-platform/tests/policy/policy-test.sh

# Security scan
trivy config --severity HIGH,CRITICAL delivery-platform/
detect-secrets scan --baseline .secrets.baseline --exclude-files '\.example$' delivery-platform/

# Kind E2E (requires kind, kubectl, helm)
./delivery-platform/tests/e2e/deploy-stack.sh dev
```

---

## Testing

```bash
# Terraform idempotency (run twice, second should show no changes)
cd delivery-platform/environments/dev
tofu plan
tofu apply
tofu plan  # Should show: "No changes. Infrastructure is up-to-date."

# Kind cluster lifecycle
kind create cluster --name test-cluster
kind delete cluster --name test-cluster

# Helm chart rendering
helm template test delivery-platform/charts/sample-app -f delivery-platform/charts/sample-app/values-dev.yaml

# Policy test with fixtures
./delivery-platform/tests/policy/policy-test.sh --fixtures-only

# Observability smoke test (requires running cluster)
./delivery-platform/tests/observability/smoke-test.sh
```

---

## Cleanup

### Destroy Everything (Local)

```bash
# Delete kind cluster (removes all workloads)
kind delete cluster --name delivery-platform-dev

# Remove kubeconfig
rm ~/.kube/config.delivery-platform-dev

# Optional: Clean up Terraform state (if you want fresh start)
cd delivery-platform/environments/dev
tofu destroy
rm -rf .terraform .terraform.lock.hcl terraform.tfstate*
```

### Destroy Staging Cluster

```bash
kind delete cluster --name delivery-platform-staging
rm ~/.kube/config.delivery-platform-staging
```

### Clean Up Docker Resources

```bash
# Remove kind node images (optional, saves disk space)
docker rmi $(docker images kindest/node -q) 2>/dev/null || true

# Prune unused Docker resources
docker system prune -f
```

---

## Limitations

| Area | Limitation | Workaround / Future Work |
|------|------------|--------------------------|
| **Persistence** | kind uses emptyDir/hostPath; data lost on cluster delete | Use cloud provider with EBS/EFS/PD for production; add Velero backups |
| **HA** | Single replica for most observability components | Increase `replicas` in values-prod.yaml; use HA modes (Thanos, Cortex, Loki/Tempo clustered) |
| **Multi-cluster** | No federation / remote write configured | Add Thanos/Prometheus federation; Grafana Cloud for unified view |
| **Ingress** | No ingress controller deployed by default | Deploy NGINX Ingress or Traefik via Helm; configure DNS |
| **Certificates** | No cert-manager / TLS automation | Add cert-manager + Let's Encrypt for production |
| **Secrets** | No external secret manager (Vault, AWS Secrets Manager) | Add External Secrets Operator; integrate with Vault/ASM |
| **Network Policies** | No Calico/Cilium network policies | Install Cilium; add NetworkPolicy resources |
| **Cost Optimization** | No Kubecost / Goldilocks / VPA | Add Goldilocks for VPA recommendations; Kubecost for cost visibility |
| **Disaster Recovery** | No backup/restore tested | Add Velero with cloud storage backend; test DR quarterly |
| **Windows Nodes** | Not tested on Windows worker nodes | Add Windows node pool; test workload compatibility |

---

## Roadmap

- [x] Task 1: Scaffold repository, Terraform modules, and CI
- [x] Task 2: Helm charts for sample applications
- [x] Task 3: Observability stack (OTel, Prometheus, Grafana, Loki, Tempo)
- [x] Task 4: ArgoCD GitOps + OPA policies
- [x] Task 5: E2E deployment script, ADR-005, complete README
- [ ] **Production Hardening**
  - [ ] Add cert-manager + Let's Encrypt for TLS
  - [ ] Add External Secrets Operator + Vault integration
  - [ ] Add Cilium CNI + NetworkPolicy examples
  - [ ] Add Velero backup/restore with S3 backend
  - [ ] Add Goldilocks / VPA for resource optimization
- [ ] **Multi-Cluster**
  - [ ] Thanos sidecar for Prometheus federation
  - [ ] Grafana Cloud or self-hosted Grafana for multi-cluster view
  - [ ] ArgoCD ApplicationSet for multi-cluster deployments
- [ ] **Developer Experience**
  - [ ] Tilt / Skaffold for local dev loop
  - [ ] DevSpace or Telepresence for remote debugging
  - [ ] Backstage software catalog integration
- [ ] **Security**
  - [ ] Kyverno policy engine (replace/augment OPA)
  - [ ] Trivy operator for runtime vulnerability scanning
  - [ ] Falco runtime security
  - [ ] SBOM generation (Syft) in CI
- [ ] **Platform Features**
  - [ ] Platform API (REST/gRPC) for self-service provisioning
  - [ ] Service mesh (Istio/Linkerd) for mTLS, traffic management
  - [ ] Event-driven architecture (Knative/Strimzi for Kafka)
  - [ ] Feature flagging (Unleash/GrowthBook)

---

## References

- [OpenTofu Documentation](https://opentofu.org/docs/)
- [kind User Guide](https://kind.sigs.k8s.io/docs/user/)
- [Kubernetes Provider](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs)
- [Helm Provider](https://registry.terraform.io/providers/hashicorp/helm/latest/docs)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [OPA Policy Language](https://www.openpolicyagent.org/docs/latest/policy-language/)
- [OpenTelemetry Collector](https://opentelemetry.io/docs/collector/)
- [Prometheus Best Practices](https://prometheus.io/docs/practices/naming/)
- [Grafana Loki](https://grafana.com/docs/loki/latest/)
- [Grafana Tempo](https://grafana.com/docs/tempo/latest/)
- [CNCF Landscape - Observability](https://landscape.cncf.io/category=observability-and-analysis)

---

## License

MIT License — see LICENSE file for details.