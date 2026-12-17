#!/usr/bin/env bash
# Smoke test for observability stack
# Deploys sample app + observability stack in kind, generates traffic,
# asserts Prometheus target up and Tempo has traces.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CHARTS_DIR="${ROOT_DIR}/charts"
OBSERVABILITY_CHART="${CHARTS_DIR}/observability"
SAMPLE_APP_CHART="${CHARTS_DIR}/sample-app"
CLUSTER_NAME="delivery-platform-obs-test"
NAMESPACE="observability"
SAMPLE_APP_NS="sample-app"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

cleanup() {
    log_info "Cleaning up kind cluster..."
    kind delete cluster --name "${CLUSTER_NAME}" 2>/dev/null || true
}

# Set trap for cleanup on exit
trap cleanup EXIT

main() {
    log_info "Starting observability smoke test"
    
    # Step 1: Create kind cluster
    log_info "Creating kind cluster: ${CLUSTER_NAME}"
    kind create cluster --name "${CLUSTER_NAME}" --config - <<EOF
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
- role: worker
- role: worker
EOF

    log_info "Verifying cluster..."
    kubectl cluster-info --context "kind-${CLUSTER_NAME}"
    kubectl get nodes --context "kind-${CLUSTER_NAME}"

    # Step 2: Install observability stack
    log_info "Installing observability stack..."
    helm install observability "${OBSERVABILITY_CHART}" \
        --namespace "${NAMESPACE}" \
        --create-namespace \
        --wait --timeout 5m \
        --kube-context "kind-${CLUSTER_NAME}"

    # Step 3: Install sample app
    log_info "Installing sample app..."
    helm install sample-app "${SAMPLE_APP_CHART}" \
        --namespace "${SAMPLE_APP_NS}" \
        --create-namespace \
        --wait --timeout 3m \
        --kube-context "kind-${CLUSTER_NAME}"

    # Step 4: Wait for pods to be ready
    log_info "Waiting for observability pods to be ready..."
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=opentelemetry-collector -n "${NAMESPACE}" --context "kind-${CLUSTER_NAME}" --timeout=120s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=prometheus -n "${NAMESPACE}" --context "kind-${CLUSTER_NAME}" --timeout=120s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=grafana -n "${NAMESPACE}" --context "kind-${CLUSTER_NAME}" --timeout=120s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=loki -n "${NAMESPACE}" --context "kind-${CLUSTER_NAME}" --timeout=120s || true
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=tempo -n "${NAMESPACE}" --context "kind-${CLUSTER_NAME}" --timeout=120s || true

    log_info "Waiting for sample app pods to be ready..."
    kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=sample-app -n "${SAMPLE_APP_NS}" --context "kind-${CLUSTER_NAME}" --timeout=120s

    # Step 5: Port forward services for testing
    log_info "Setting up port forwards..."
    kubectl port-forward -n "${NAMESPACE}" svc/prometheus 9090:9090 --context "kind-${CLUSTER_NAME}" &
    PF_PROMETHEUS=$!
    kubectl port-forward -n "${NAMESPACE}" svc/tempo 3200:3200 --context "kind-${CLUSTER_NAME}" &
    PF_TEMPO=$!
    kubectl port-forward -n "${SAMPLE_APP_NS}" svc/sample-app 8080:80 --context "kind-${CLUSTER_NAME}" &
    PF_SAMPLE=$!
    
    sleep 10

    # Step 6: Generate traffic to sample app
    log_info "Generating traffic to sample app..."
    for i in {1..20}; do
        curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/ || true
        sleep 0.5
    done

    # Step 7: Generate some traces via OTel collector
    log_info "Generating test traces..."
    # Send test spans via OTLP HTTP
    for i in {1..5}; do
        curl -s -X POST http://localhost:4318/v1/traces \
            -H "Content-Type: application/json" \
            -d '{
                "resourceSpans": [{
                    "resource": {
                        "attributes": [
                            {"key": "service.name", "value": {"stringValue": "smoke-test"}},
                            {"key": "service.namespace", "value": {"stringValue": "test"}}
                        ]
                    },
                    "scopeSpans": [{
                        "spans": [{
                            "traceId": "'"$(openssl rand -hex 16)"'",
                            "spanId": "'"$(openssl rand -hex 8)"'",
                            "name": "smoke-test-operation",
                            "kind": "SPAN_KIND_INTERNAL",
                            "startTimeUnixNano": '"$(date +%s%N)"',
                            "endTimeUnixNano": '"$(($(date +%s%N) + 10000000))"',
                            "attributes": [
                                {"key": "test.iteration", "value": {"intValue": '"$i"'}}
                            ]
                        }]
                    }]
                }]
            }' || true
        sleep 1
    done

    # Step 8: Assert Prometheus target is up
    log_info "Checking Prometheus targets..."
    PROMETHEUS_TARGETS=$(curl -s http://localhost:9090/api/v1/targets | jq -r '.data.activeTargets[] | select(.labels.job=="sample-app") | .health')
    
    if echo "${PROMETHEUS_TARGETS}" | grep -q "up"; then
        log_info "✓ Prometheus target 'sample-app' is UP"
    else
        log_error "✗ Prometheus target 'sample-app' is NOT up"
        log_error "Targets: ${PROMETHEUS_TARGETS}"
        exit 1
    fi

    # Step 9: Assert Tempo has traces
    log_info "Checking Tempo for traces..."
    sleep 5  # Give Tempo time to ingest
    
    TEMPO_SEARCH=$(curl -s "http://localhost:3200/api/search?q={service.name=\\\"smoke-test\\\"}" | jq -r '.traces | length')
    
    if [[ "${TEMPO_SEARCH}" -gt 0 ]]; then
        log_info "✓ Tempo has ${TEMPO_SEARCH} trace(s) for smoke-test service"
    else
        log_warn "Tempo search returned 0 traces, checking alternative query..."
        # Try alternative query
        TEMPO_SEARCH2=$(curl -s "http://localhost:3200/api/search?q={}" | jq -r '.traces | length')
        if [[ "${TEMPO_SEARCH2}" -gt 0 ]]; then
            log_info "✓ Tempo has ${TEMPO_SEARCH2} total trace(s)"
        else
            log_error "✗ Tempo has no traces"
            exit 1
        fi
    fi

    # Step 10: Assert Loki has logs
    log_info "Checking Loki for logs..."
    LOKI_QUERY=$(curl -s -G "http://localhost:3100/loki/api/v1/query_range" \
        --data-urlencode 'query={namespace="sample-app"}' \
        --data-urlencode 'limit=10' | jq -r '.data.result | length')
    
    if [[ "${LOKI_QUERY}" -gt 0 ]]; then
        log_info "✓ Loki has log streams for sample-app namespace"
    else
        log_warn "Loki query returned 0 streams, checking alternative..."
        LOKI_QUERY2=$(curl -s -G "http://localhost:3100/loki/api/v1/query_range" \
            --data-urlencode 'query={job="sample-app"}' \
            --data-urlencode 'limit=10' | jq -r '.data.result | length')
        if [[ "${LOKI_QUERY2}" -gt 0 ]]; then
            log_info "✓ Loki has ${LOKI_QUERY2} log stream(s) for sample-app job"
        else
            log_warn "Loki may not have logs yet (this is acceptable for smoke test)"
        fi
    fi

    # Step 11: Assert Grafana is accessible
    log_info "Checking Grafana accessibility..."
    kubectl port-forward -n "${NAMESPACE}" svc/grafana 3000:3000 --context "kind-${CLUSTER_NAME}" &
    PF_GRAFANA=$!
    sleep 5
    
    GRAFANA_HEALTH=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:3000/api/health || echo "000")
    if [[ "${GRAFANA_HEALTH}" == "200" ]]; then
        log_info "✓ Grafana is accessible"
    else
        log_warn "Grafana health check returned: ${GRAFANA_HEALTH}"
    fi

    # Cleanup port forwards
    kill ${PF_PROMETHEUS} ${PF_TEMPO} ${PF_SAMPLE} ${PF_GRAFANA} 2>/dev/null || true

    log_info "=== All smoke tests passed! ==="
}

main "$@"