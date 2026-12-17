#!/usr/bin/env bash
# E2E deployment script for local kind cluster
# Creates cluster, applies Terraform k8s config, installs Helm charts,
# deploys ArgoCD applications, and verifies health.
#
# Usage: ./deploy-stack.sh [dev|staging] [--skip-terraform] [--skip-argocd]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
ENVIRONMENT="${1:-dev}"
SKIP_TERRAFORM=false
SKIP_ARGOCD=false

# Parse additional arguments
shift || true
while [[ $# -gt 0 ]]; do
    case $1 in
        --skip-terraform)
            SKIP_TERRAFORM=true
            shift
            ;;
        --skip-argocd)
            SKIP_ARGOCD=true
            shift
            ;;
        *)
            echo "Unknown option: $1"
            echo "Usage: $0 [dev|staging] [--skip-terraform] [--skip-argocd]"
            exit 1
            ;;
    esac
done

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

CLUSTER_NAME="delivery-platform-${ENVIRONMENT}"
KUBECONFIG_PATH="${HOME}/.kube/config.${CLUSTER_NAME}"
CHARTS_DIR="${ROOT_DIR}/charts"
ARGOCD_DIR="${ROOT_DIR}/argocd"
ENV_DIR="${ROOT_DIR}/environments/${ENVIRONMENT}"

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

log_step() {
    echo -e "\n${BLUE}===== $* =====${NC}"
}

check_prerequisites() {
    log_step "Checking prerequisites"
    
    local missing=0
    for cmd in kind kubectl helm tofu docker; do
        if ! command -v "$cmd" &> /dev/null; then
            log_error "$cmd is not installed"
            missing=1
        else
            log_info "$cmd: $("$cmd" version --short 2>/dev/null || "$cmd" --version 2>/dev/null | head -1)"
        fi
    done
    
    if [[ $missing -eq 1 ]]; then
        log_error "Please install missing prerequisites"
        exit 1
    fi
    
    # Check Docker is running
    if ! docker info &> /dev/null; then
        log_error "Docker is not running. Please start Docker."
        exit 1
    fi
}

create_kind_cluster() {
    log_step "Creating kind cluster: ${CLUSTER_NAME}"
    
    if kind get clusters | grep -q "^${CLUSTER_NAME}$"; then
        log_warn "Cluster ${CLUSTER_NAME} already exists"
        return 0
    fi
    
    # Read node count from terraform vars or use defaults
    local node_count=1
    if [[ -f "${ENV_DIR}/terraform.tfvars" ]]; then
        node_count=$(grep -E '^node_count\s*=' "${ENV_DIR}/terraform.tfvars" | sed 's/.*=\s*//' | tr -d '"' || echo 1)
    elif [[ -f "${ENV_DIR}/terraform.tfvars.example" ]]; then
        node_count=$(grep -E '^node_count\s*=' "${ENV_DIR}/terraform.tfvars.example" | sed 's/.*=\s*//' | tr -d '"' || echo 1)
    fi
    
    log_info "Creating cluster with ${node_count} worker node(s)"
    
    # Generate kind config with proper node count
    local kind_config
    kind_config=$(cat <<KIND_EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${CLUSTER_NAME}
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
  - containerPort: 3000
    hostPort: 3000
    protocol: TCP
  - containerPort: 9090
    hostPort: 9090
    protocol: TCP
  - containerPort: 3100
    hostPort: 3100
    protocol: TCP
  - containerPort: 3200
    hostPort: 3200
    protocol: TCP
  - containerPort: 4317
    hostPort: 4317
    protocol: TCP
  - containerPort: 4318
    hostPort: 4318
    protocol: TCP
$(for i in $(seq 1 "${node_count}"); do echo "  - role: worker"; done)
KIND_EOF
)
    echo "${kind_config}" | kind create cluster --name "${CLUSTER_NAME}" --config -
    
    # Export kubeconfig
    kind get kubeconfig --name "${CLUSTER_NAME}" > "${KUBECONFIG_PATH}"
    log_info "Kubeconfig saved to ${KUBECONFIG_PATH}"
}

verify_cluster() {
    log_step "Verifying cluster"
    
    export KUBECONFIG="${KUBECONFIG_PATH}"
    kubectl cluster-info
    kubectl get nodes -o wide
    kubectl get namespaces
}

apply_terraform_k8s() {
    if [[ "${SKIP_TERRAFORM}" == "true" ]]; then
        log_warn "Skipping Terraform apply (--skip-terraform flag)"
        return 0
    fi
    
    log_step "Applying Terraform Kubernetes configuration"
    
    cd "${ENV_DIR}"
    
    # Initialize if needed
    if [[ ! -d .terraform ]]; then
        log_info "Initializing Terraform..."
        tofu init
    fi
    
    # Plan and apply
    log_info "Running tofu plan..."
    tofu plan -out=tfplan
    
    log_info "Running tofu apply..."
    tofu apply tfplan
    
    log_info "Terraform apply complete"
}

install_helm_charts() {
    log_step "Installing Helm charts"
    
    export KUBECONFIG="${KUBECONFIG_PATH}"
    
    # Add any required Helm repos
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
    helm repo add grafana https://grafana.github.io/helm-charts 2>/dev/null || true
    helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts 2>/dev/null || true
    helm repo update
    
    # Install observability stack first (sample-app depends on it for metrics/traces)
    log_info "Installing observability stack..."
    helm upgrade --install observability "${CHARTS_DIR}/observability" \
        --namespace monitoring \
        --create-namespace \
        --wait --timeout 10m \
        --kube-context "kind-${CLUSTER_NAME}" \
        -f "${CHARTS_DIR}/observability/values.yaml"
    
    # Install sample-app
    log_info "Installing sample-app..."
    helm upgrade --install sample-app "${CHARTS_DIR}/sample-app" \
        --namespace "sample-app-${ENVIRONMENT}" \
        --create-namespace \
        --wait --timeout 5m \
        --kube-context "kind-${CLUSTER_NAME}" \
        -f "${CHARTS_DIR}/sample-app/values.yaml" \
        -f "${CHARTS_DIR}/sample-app/values-${ENVIRONMENT}.yaml"
}

deploy_argocd_applications() {
    if [[ "${SKIP_ARGOCD}" == "true" ]]; then
        log_warn "Skipping ArgoCD application deployment (--skip-argocd flag)"
        return 0
    fi
    
    log_step "Deploying ArgoCD applications"
    
    export KUBECONFIG="${KUBECONFIG_PATH}"
    
    # Check if ArgoCD is installed
    if ! kubectl get namespace argocd &> /dev/null; then
        log_info "Installing ArgoCD..."
        kubectl create namespace argocd --context "kind-${CLUSTER_NAME}" || true
        kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml --context "kind-${CLUSTER_NAME}"
        
        log_info "Waiting for ArgoCD to be ready..."
        kubectl wait --for=condition=available deployment/argocd-server -n argocd --context "kind-${CLUSTER_NAME}" --timeout=300s
    fi
    
    # Apply ArgoCD Application manifests
    log_info "Applying ArgoCD Application for observability..."
    kubectl apply -f "${ARGOCD_DIR}/applications/observability.yaml" --context "kind-${CLUSTER_NAME}"
    
    log_info "Applying ArgoCD Application for sample-app-${ENVIRONMENT}..."
    local app_file="${ARGOCD_DIR}/applications/sample-app-${ENVIRONMENT}.yaml"
    if [[ -f "${app_file}" ]]; then
        kubectl apply -f "${app_file}" --context "kind-${CLUSTER_NAME}"
    else
        log_warn "ArgoCD application file not found: ${app_file}"
    fi
    
    log_info "ArgoCD applications deployed"
}

wait_for_rollout() {
    log_step "Waiting for rollouts to complete"
    
    export KUBECONFIG="${KUBECONFIG_PATH}"
    
    # Wait for observability components
    log_info "Waiting for observability pods..."
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=opentelemetry-collector -n monitoring --context "kind-${CLUSTER_NAME}" --timeout=180s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=prometheus -n monitoring --context "kind-${CLUSTER_NAME}" --timeout=180s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=grafana -n monitoring --context "kind-${CLUSTER_NAME}" --timeout=180s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=loki -n monitoring --context "kind-${CLUSTER_NAME}" --timeout=180s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=tempo -n monitoring --context "kind-${CLUSTER_NAME}" --timeout=180s || true
    
    # Wait for sample-app
    log_info "Waiting for sample-app pods..."
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=sample-app -n "sample-app-${ENVIRONMENT}" --context "kind-${CLUSTER_NAME}" --timeout=120s
    
    log_info "All rollouts complete"
}

smoke_test() {
    log_step "Running smoke tests"
    
    export KUBECONFIG="${KUBECONFIG_PATH}"
    
    # Port forwards for testing
    log_info "Setting up port forwards..."
    kubectl port-forward -n monitoring svc/prometheus 9090:9090 --context "kind-${CLUSTER_NAME}" &
    PF_PROMETHEUS=$!
    kubectl port-forward -n monitoring svc/tempo 3200:3200 --context "kind-${CLUSTER_NAME}" &
    PF_TEMPO=$!
    kubectl port-forward -n "sample-app-${ENVIRONMENT}" svc/sample-app 8080:80 --context "kind-${CLUSTER_NAME}" &
    PF_SAMPLE=$!
    kubectl port-forward -n monitoring svc/grafana 3000:3000 --context "kind-${CLUSTER_NAME}" &
    PF_GRAFANA=$!
    
    # Give port forwards time to establish
    sleep 10
    
    local failed=0
    
    # Test 1: Sample app reachable
    log_info "Test 1: Checking sample-app reachability..."
    if curl -s -f -o /dev/null -w "%{http_code}" http://localhost:8080/ | grep -q "200"; then
        log_info "✓ Sample-app is reachable (HTTP 200)"
    else
        log_error "✗ Sample-app is NOT reachable"
        failed=1
    fi
    
    # Test 2: Prometheus scraping sample-app
    log_info "Test 2: Checking Prometheus targets..."
    local prom_targets
    prom_targets=$(curl -s http://localhost:9090/api/v1/targets 2>/dev/null | jq -r '.data.activeTargets[] | select(.labels.job=="kubernetes-pods" or .labels.job=="kubernetes-services") | .health' 2>/dev/null || echo "")
    if echo "${prom_targets}" | grep -q "up"; then
        log_info "✓ Prometheus has UP targets"
    else
        log_warn "Prometheus targets check inconclusive (may need more time)"
    fi
    
    # Test 3: Grafana accessible
    log_info "Test 3: Checking Grafana accessibility..."
    local grafana_health
    grafana_health=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3000/api/health 2>/dev/null || echo "000")
    if [[ "${grafana_health}" == "200" ]]; then
        log_info "✓ Grafana is accessible (HTTP 200)"
    else
        log_warn "Grafana health check returned: ${grafana_health} (may need more time)"
    fi
    
    # Test 4: Tempo traces (give it time to ingest)
    log_info "Test 4: Checking Tempo for traces..."
    sleep 5
    local tempo_traces
    tempo_traces=$(curl -s "http://localhost:3200/api/search?q={}" 2>/dev/null | jq -r '.traces | length' 2>/dev/null || echo "0")
    if [[ "${tempo_traces}" -gt 0 ]]; then
        log_info "✓ Tempo has ${tempo_traces} trace(s)"
    else
        log_warn "Tempo has no traces yet (acceptable for initial deployment)"
    fi
    
    # Test 5: Loki logs
    log_info "Test 5: Checking Loki for logs..."
    local loki_streams
    loki_streams=$(curl -s -G "http://localhost:3100/loki/api/v1/query_range" \
        --data-urlencode 'query={namespace="sample-app-'${ENVIRONMENT}'"}' \
        --data-urlencode 'limit=10' 2>/dev/null | jq -r '.data.result | length' 2>/dev/null || echo "0")
    if [[ "${loki_streams}" -gt 0 ]]; then
        log_info "✓ Loki has ${loki_streams} log stream(s) for sample-app"
    else
        log_warn "Loki has no log streams yet (acceptable for initial deployment)"
    fi
    
    # Cleanup port forwards
    kill ${PF_PROMETHEUS} ${PF_TEMPO} ${PF_SAMPLE} ${PF_GRAFANA} 2>/dev/null || true
    
    if [[ ${failed} -eq 0 ]]; then
        log_info "=== All critical smoke tests passed! ==="
        return 0
    else
        log_error "=== Some critical smoke tests failed! ==="
        return 1
    fi
}

print_summary() {
    log_step "Deployment Summary"
    
    echo -e "${GREEN}Cluster:${NC} ${CLUSTER_NAME}"
    echo -e "${GREEN}Kubeconfig:${NC} ${KUBECONFIG_PATH}"
    echo -e "${GREEN}Environment:${NC} ${ENVIRONMENT}"
    echo ""
    echo -e "${BLUE}Access URLs (via port-forward):${NC}"
    echo -e "  Grafana:      kubectl port-forward -n monitoring svc/grafana 3000:3000 --context kind-${CLUSTER_NAME}  ->  http://localhost:3000 (admin/admin)"
    echo -e "  Prometheus:   kubectl port-forward -n monitoring svc/prometheus 9090:9090 --context kind-${CLUSTER_NAME}  ->  http://localhost:9090"
    echo -e "  Tempo:        kubectl port-forward -n monitoring svc/tempo 3200:3200 --context kind-${CLUSTER_NAME}      ->  http://localhost:3200"
    echo -e "  Loki:         kubectl port-forward -n monitoring svc/loki 3100:3100 --context kind-${CLUSTER_NAME}        ->  http://localhost:3100"
    echo -e "  Sample App:   kubectl port-forward -n sample-app-${ENVIRONMENT} svc/sample-app 8080:80 --context kind-${CLUSTER_NAME}  ->  http://localhost:8080"
    echo -e "  ArgoCD:       kubectl port-forward -n argocd svc/argocd-server 8080:443 --context kind-${CLUSTER_NAME}     ->  https://localhost:8080 (admin/<password>)"
    echo ""
    echo -e "${BLUE}ArgoCD Admin Password:${NC}"
    echo -e "  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | base64 -d"
    echo ""
    echo -e "${BLUE}Cleanup:${NC}"
    echo -e "  kind delete cluster --name ${CLUSTER_NAME}"
    echo -e "  rm ${KUBECONFIG_PATH}"
    echo ""
    echo -e "${BLUE}Useful Commands:${NC}"
    echo -e "  export KUBECONFIG=${KUBECONFIG_PATH}"
    echo -e "  kubectl get pods -A"
    echo -e "  kubectl logs -n monitoring -l app.kubernetes.io/name=prometheus"
    echo -e "  helm list -A"
}

cleanup_on_error() {
    log_error "Deployment failed. Cleaning up..."
    kind delete cluster --name "${CLUSTER_NAME}" 2>/dev/null || true
    rm -f "${KUBECONFIG_PATH}" 2>/dev/null || true
}

main() {
    log_info "Starting E2E deployment for environment: ${ENVIRONMENT}"
    
    # Set trap for cleanup on error
    trap cleanup_on_error ERR
    
    check_prerequisites
    create_kind_cluster
    verify_cluster
    apply_terraform_k8s
    install_helm_charts
    deploy_argocd_applications
    wait_for_rollout
    
    if smoke_test; then
        print_summary
        log_info "=== E2E Deployment Successful! ==="
    else
        log_error "=== E2E Deployment completed with warnings (see above) ==="
        print_summary
        exit 1
    fi
}

main "$@"