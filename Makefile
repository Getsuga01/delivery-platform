# Makefile for Delivery Platform (IaC)
# Usage: make <target>

.PHONY: help fmt validate plan apply destroy lint policy-test kind-up kind-down deploy-dev deploy-staging clean verify

TF_VERSION := 1.9.0
HELM_VERSION := 3.13.0

help:
	@echo "Delivery Platform - Available targets:"
	@echo "  fmt              - Format Terraform/OpenTofu"
	@echo "  validate         - Validate Terraform and Helm"
	@echo "  plan             - Run tofu plan for dev and staging"
	@echo "  apply-dev        - Apply Terraform for dev"
	@echo "  apply-staging    - Apply Terraform for staging"
	@echo "  destroy          - Destroy Terraform resources"
	@echo "  lint             - Lint Helm charts"
	@echo "  policy-test      - Run OPA policy tests with conftest"
	@echo "  kind-up          - Create kind cluster"
	@echo "  kind-down        - Delete kind cluster"
	@echo "  deploy-dev       - Full deploy to dev (kind + helm + argocd)"
	@echo "  deploy-staging   - Full deploy to staging"
	@echo "  clean            - Clean artifacts"
	@echo "  verify           - Run all CI checks locally"

fmt:
	tofu fmt -recursive

validate:
	tofu fmt -check -recursive
	tofu -chdir=environments/dev init -backend=false && tofu -chdir=environments/dev validate
	tofu -chdir=environments/staging init -backend=false && tofu -chdir=environments/staging validate
	helm lint charts/sample-app
	helm lint charts/observability

plan:
	tofu -chdir=environments/dev plan -out=tfplan-dev
	tofu -chdir=environments/staging plan -out=tfplan-staging

apply-dev:
	tofu -chdir=environments/dev apply tfplan-dev

apply-staging:
	tofu -chdir=environments/staging apply tfplan-staging

destroy:
	tofu -chdir=environments/dev destroy -auto-approve
	tofu -chdir=environments/staging destroy -auto-approve

lint:
	helm lint charts/sample-app
	helm lint charts/observability

policy-test:
	@mkdir -p /tmp/rendered
	helm template sample-app-dev charts/sample-app -f charts/sample-app/values-dev.yaml > /tmp/rendered/sample-app-dev.yaml
	helm template sample-app-staging charts/sample-app -f charts/sample-app/values-staging.yaml > /tmp/rendered/sample-app-staging.yaml
	helm template observability charts/observability > /tmp/rendered/observability.yaml
	conftest test /tmp/rendered/*.yaml --policy policies/ --output table

kind-up:
	kind create cluster --name delivery-platform --config=kind-config.yaml || true
	kubectl cluster-info --context kind-delivery-platform

kind-down:
	kind delete cluster --name delivery-platform || true

deploy-dev: kind-up
	helm install observability charts/observability -n monitoring --create-namespace --wait --timeout 5m
	helm install sample-app-dev charts/sample-app -n dev --create-namespace -f charts/sample-app/values-dev.yaml --wait --timeout 5m
	kubectl apply -f argocd/applications/sample-app-dev.yaml
	kubectl apply -f argocd/applications/observability.yaml
	@echo "Waiting for deployments..."
	kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=sample-app -n dev --timeout=120s
	kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=prometheus -n monitoring --timeout=120s
	@echo "Dev deployment complete!"

deploy-staging: kind-up
	helm install observability charts/observability -n monitoring --create-namespace --wait --timeout 5m
	helm install sample-app-staging charts/sample-app -n staging --create-namespace -f charts/sample-app/values-staging.yaml --wait --timeout 5m
	kubectl apply -f argocd/applications/sample-app-staging.yaml
	kubectl apply -f argocd/applications/observability.yaml
	@echo "Waiting for deployments..."
	kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=sample-app -n staging --timeout=120s
	kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=prometheus -n monitoring --timeout=120s
	@echo "Staging deployment complete!"

clean:
	rm -rf .terraform/ environments/dev/.terraform/ environments/staging/.terraform/
	rm -f *.tfplan environments/dev/*.tfplan environments/staging/*.tfplan
	kind delete cluster --name delivery-platform 2>/dev/null || true

verify: fmt validate lint policy-test
	@echo "All checks passed!"