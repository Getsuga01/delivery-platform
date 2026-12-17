#!/usr/bin/env bash
# Chart test script for sample-app
# This script validates the Helm chart renders correctly with different value files.

set -euo pipefail

CHART_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHART_PATH="${CHART_DIR}"

echo "Testing Helm chart at: ${CHART_PATH}"

# Function to test a value file
test_values() {
    local values_file="$1"
    local release_name="$2"
    
    echo "=== Testing with ${values_file} ==="
    
    # Test helm lint
    echo "Running helm lint..."
    helm lint "${CHART_PATH}" -f "${CHART_PATH}/${values_file}"
    
    # Test helm template (dry-run render)
    echo "Running helm template..."
    helm template "${release_name}" "${CHART_PATH}" -f "${CHART_PATH}/${values_file}" > /dev/null
    
    # Test helm install --dry-run
    echo "Running helm install --dry-run..."
    helm install "${release_name}" "${CHART_PATH}" \
        -f "${CHART_PATH}/${values_file}" \
        --dry-run \
        --namespace test-ns \
        --create-namespace > /dev/null
    
    echo "✓ ${values_file} passed all tests"
    echo ""
}

# Test with default values
test_values "values.yaml" "sample-app-default"

# Test with dev values
test_values "values-dev.yaml" "sample-app-dev"

# Test with staging values
test_values "values-staging.yaml" "sample-app-staging"

echo "=== All tests passed! ==="