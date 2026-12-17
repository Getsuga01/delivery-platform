#!/usr/bin/env bash
# Policy test script for OPA/Conftest validation
# Runs conftest test against Helm-rendered manifests and test fixtures

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
POLICIES_DIR="${PROJECT_ROOT}/policies"
CHARTS_DIR="${PROJECT_ROOT}/charts"
TEST_FIXTURES="${SCRIPT_DIR}/conftest-test.yaml"

echo -e "${BLUE}=== OPA Policy Test Runner ===${NC}"
echo "Project root: ${PROJECT_ROOT}"
echo "Policies dir: ${POLICIES_DIR}"
echo "Charts dir: ${CHARTS_DIR}"
echo "Test fixtures: ${TEST_FIXTURES}"
echo ""

# Function to check if conftest is installed
check_conftest() {
    if ! command -v conftest &> /dev/null; then
        echo -e "${YELLOW}conftest not found, installing...${NC}"
        install_conftest
    else
        echo -e "${GREEN}conftest found: $(conftest version)${NC}"
    fi
}

# Function to install conftest
install_conftest() {
    local version="0.52.0"
    local os="linux"
    local arch="amd64"
    local url="https://github.com/open-policy-agent/conftest/releases/download/v${version}/conftest_${version}_${os}_${arch}.tar.gz"
    
    curl -L -o /tmp/conftest.tar.gz "${url}"
    tar -xzf /tmp/conftest.tar.gz -C /tmp/
    sudo mv /tmp/conftest /usr/local/bin/
    rm -f /tmp/conftest.tar.gz
    echo -e "${GREEN}conftest installed: $(conftest version)${NC}"
}

# Function to check if helm is installed
check_helm() {
    if ! command -v helm &> /dev/null; then
        echo -e "${RED}helm not found. Please install helm first.${NC}"
        exit 1
    else
        echo -e "${GREEN}helm found: $(helm version --short)${NC}"
    fi
}

# Function to render Helm charts and test with conftest
test_helm_charts() {
    echo -e "\n${BLUE}=== Testing Helm Charts ===${NC}"
    local failed=0
    
    for chart_dir in "${CHARTS_DIR}"/*/; do
        if [ ! -d "${chart_dir}" ]; then
            continue
        fi
        
        chart_name=$(basename "${chart_dir}")
        echo -e "\n${YELLOW}Testing chart: ${chart_name}${NC}"
        
        # Test with default values
        echo "  Rendering with default values..."
        if helm template "test-${chart_name}" "${chart_dir}" -f "${chart_dir}/values.yaml" 2>/dev/null | conftest test -p "${POLICIES_DIR}" -; then
            echo -e "  ${GREEN}✓ Default values pass${NC}"
        else
            echo -e "  ${RED}✗ Default values fail${NC}"
            failed=1
        fi
        
        # Test with dev values if exists
        if [ -f "${chart_dir}/values-dev.yaml" ]; then
            echo "  Rendering with dev values..."
            if helm template "test-${chart_name}-dev" "${chart_dir}" -f "${chart_dir}/values.yaml" -f "${chart_dir}/values-dev.yaml" 2>/dev/null | conftest test -p "${POLICIES_DIR}" -; then
                echo -e "  ${GREEN}✓ Dev values pass${NC}"
            else
                echo -e "  ${RED}✗ Dev values fail${NC}"
                failed=1
            fi
        fi
        
        # Test with staging values if exists
        if [ -f "${chart_dir}/values-staging.yaml" ]; then
            echo "  Rendering with staging values..."
            if helm template "test-${chart_name}-staging" "${chart_dir}" -f "${chart_dir}/values.yaml" -f "${chart_dir}/values-staging.yaml" 2>/dev/null | conftest test -p "${POLICIES_DIR}" -; then
                echo -e "  ${GREEN}✓ Staging values pass${NC}"
            else
                echo -e "  ${RED}✗ Staging values fail${NC}"
                failed=1
            fi
        fi
    done
    
    return ${failed}
}

# Function to test policy fixtures
test_fixtures() {
    echo -e "\n${BLUE}=== Testing Policy Fixtures ===${NC}"
    
    if [ ! -f "${TEST_FIXTURES}" ]; then
        echo -e "${YELLOW}No test fixtures found at ${TEST_FIXTURES}${NC}"
        return 0
    fi
    
    echo "Running conftest against test fixtures..."
    if conftest test -p "${POLICIES_DIR}" "${TEST_FIXTURES}"; then
        echo -e "${GREEN}✓ All fixture tests passed${NC}"
        return 0
    else
        echo -e "${RED}✗ Some fixture tests failed${NC}"
        return 1
    fi
}

# Function to run kubeconftest (if available)
test_kubeconftest() {
    echo -e "\n${BLUE}=== Testing with kubeconftest (dry-run) ===${NC}"
    
    if ! command -v kubeconftest &> /dev/null; then
        echo -e "${YELLOW}kubeconftest not found, skipping k8s validation${NC}"
        echo "Install with: go install github.com/opslevel/kubeconftest@latest"
        return 0
    fi
    
    local failed=0
    
    for chart_dir in "${CHARTS_DIR}"/*/; do
        if [ ! -d "${chart_dir}" ]; then
            continue
        fi
        
        chart_name=$(basename "${chart_dir}")
        echo -e "\n${YELLOW}kubeconftest for chart: ${chart_name}${NC}"
        
        # Render with default values and validate
        if helm template "test-${chart_name}" "${chart_dir}" -f "${chart_dir}/values.yaml" 2>/dev/null | kubeconftest -; then
            echo -e "  ${GREEN}✓ kubeconftest validation passed${NC}"
        else
            echo -e "  ${RED}✗ kubeconftest validation failed${NC}"
            failed=1
        fi
    done
    
    return ${failed}
}

# Function to generate policy report
generate_report() {
    echo -e "\n${BLUE}=== Generating Policy Report ===${NC}"
    
    local report_dir="${PROJECT_ROOT}/policy-report"
    mkdir -p "${report_dir}"
    
    # Test all charts and output as table
    for chart_dir in "${CHARTS_DIR}"/*/; do
        if [ ! -d "${chart_dir}" ]; then
            continue
        fi
        
        chart_name=$(basename "${chart_dir}")
        echo "Generating report for ${chart_name}..."
        
        helm template "test-${chart_name}" "${chart_dir}" -f "${chart_dir}/values.yaml" 2>/dev/null \
            | conftest test -p "${POLICIES_DIR}" -o table > "${report_dir}/${chart_name}-default.txt" 2>&1 || true
        
        if [ -f "${chart_dir}/values-dev.yaml" ]; then
            helm template "test-${chart_name}-dev" "${chart_dir}" -f "${chart_dir}/values.yaml" -f "${chart_dir}/values-dev.yaml" 2>/dev/null \
                | conftest test -p "${POLICIES_DIR}" -o table > "${report_dir}/${chart_name}-dev.txt" 2>&1 || true
        fi
        
        if [ -f "${chart_dir}/values-staging.yaml" ]; then
            helm template "test-${chart_name}-staging" "${chart_dir}" -f "${chart_dir}/values.yaml" -f "${chart_dir}/values-staging.yaml" 2>/dev/null \
                | conftest test -p "${POLICIES_DIR}" -o table > "${report_dir}/${chart_name}-staging.txt" 2>&1 || true
        fi
    done
    
    echo -e "${GREEN}Reports generated in ${report_dir}${NC}"
}

# Main execution
main() {
    local run_fixtures=true
    local run_charts=true
    local run_kubeconftest=false
    local generate_report_flag=false
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --fixtures-only)
                run_charts=false
                shift
                ;;
            --charts-only)
                run_fixtures=false
                shift
                ;;
            --kubeconftest)
                run_kubeconftest=true
                shift
                ;;
            --report)
                generate_report_flag=true
                shift
                ;;
            --help)
                echo "Usage: $0 [options]"
                echo "Options:"
                echo "  --fixtures-only    Run only fixture tests"
                echo "  --charts-only      Run only Helm chart tests"
                echo "  --kubeconftest     Also run kubeconftest validation"
                echo "  --report           Generate detailed policy reports"
                echo "  --help             Show this help"
                exit 0
                ;;
            *)
                echo -e "${RED}Unknown option: $1${NC}"
                exit 1
                ;;
        esac
    done
    
    check_conftest
    check_helm
    
    local overall_failed=0
    
    if [ "${run_fixtures}" = true ]; then
        test_fixtures || overall_failed=1
    fi
    
    if [ "${run_charts}" = true ]; then
        test_helm_charts || overall_failed=1
    fi
    
    if [ "${run_kubeconftest}" = true ]; then
        test_kubeconftest || overall_failed=1
    fi
    
    if [ "${generate_report_flag}" = true ]; then
        generate_report
    fi
    
    echo -e "\n${BLUE}=== Summary ===${NC}"
    if [ ${overall_failed} -eq 0 ]; then
        echo -e "${GREEN}✓ All policy tests passed!${NC}"
        exit 0
    else
        echo -e "${RED}✗ Some policy tests failed!${NC}"
        exit 1
    fi
}

main "$@"