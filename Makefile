.DEFAULT_GOAL := help

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c

TF_DIRS := $(shell find modules stacks examples -maxdepth 2 -name '*.tf' -exec dirname {} \; 2>/dev/null | sort -u)

.PHONY: help check-tools fmt fmt-check validate test lint security secrets workflow-lint docs docs-check check-all

help: ## Show available repository targets
	@printf "Enterprise AWS Landing Zone — Offline Validation Targets\n\n"
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

check-tools: ## Check availability of local DevSecOps tools
	@for cmd in terraform tflint checkov terraform-docs gitleaks actionlint python3 git; do \
		printf "%-16s: " "$$cmd"; \
		if command -v "$$cmd" >/dev/null 2>&1; then \
			"$$cmd" --version 2>&1 | head -n 1; \
		else \
			printf "not installed\n"; \
		fi; \
	done

fmt: ## Format all Terraform files recursively
	@command -v terraform >/dev/null 2>&1 || { echo "ERROR: terraform is not installed"; exit 1; }
	@terraform fmt -recursive

fmt-check: ## Verify Terraform formatting without modifying files
	@command -v terraform >/dev/null 2>&1 || { echo "ERROR: terraform is not installed"; exit 1; }
	@terraform fmt -check -recursive -diff

validate: ## Run terraform init -backend=false and validate across modules, stacks, and examples
	@command -v terraform >/dev/null 2>&1 || { echo "ERROR: terraform is not installed"; exit 1; }
	@if [ -z "$(TF_DIRS)" ]; then \
		echo "No Terraform directories found yet."; \
		exit 0; \
	fi
	@for dir in $(TF_DIRS); do \
		echo "==> Validating $$dir"; \
		terraform -chdir="$$dir" init -backend=false -input=false -no-color >/dev/null; \
		terraform -chdir="$$dir" validate -no-color; \
	done

test: ## Run offline Terraform native tests (mocked providers)
	@command -v terraform >/dev/null 2>&1 || { echo "ERROR: terraform is not installed"; exit 1; }
	@TEST_DIRS=$$(find modules stacks examples -type d -name 'tests' -exec dirname {} \; 2>/dev/null | sort -u); \
	if [ -z "$$TEST_DIRS" ]; then \
		echo "No Terraform test directories found yet."; \
		exit 0; \
	fi; \
	for dir in $$TEST_DIRS; do \
		echo "==> Testing $$dir"; \
		terraform -chdir="$$dir" init -backend=false -input=false -no-color >/dev/null; \
		terraform -chdir="$$dir" test -no-color; \
	done

lint: ## Run TFLint across Terraform directories
	@command -v tflint >/dev/null 2>&1 || { echo "ERROR: tflint is not installed"; exit 1; }
	@if [ -z "$(TF_DIRS)" ]; then \
		echo "No Terraform directories found yet."; \
		exit 0; \
	fi
	@tflint --init
	@tflint --recursive

security: ## Run Checkov static security analysis (offline)
	@command -v checkov >/dev/null 2>&1 || { echo "ERROR: checkov is not installed"; exit 1; }
	@if [ -z "$(TF_DIRS)" ]; then \
		echo "No Terraform directories found yet."; \
		exit 0; \
	fi
	@checkov --directory . --framework terraform

secrets: ## Run Gitleaks secret detection against the repository
	@command -v gitleaks >/dev/null 2>&1 || { echo "ERROR: gitleaks is not installed"; exit 1; }
	@gitleaks detect --source . --no-git --verbose

workflow-lint: ## Validate GitHub Actions workflows with actionlint
	@command -v actionlint >/dev/null 2>&1 || { echo "ERROR: actionlint is not installed"; exit 1; }
	@if [ ! -d ".github/workflows" ]; then \
		echo "No .github/workflows directory found yet."; \
		exit 0; \
	fi
	@actionlint

docs: ## Regenerate module documentation with terraform-docs
	@command -v terraform-docs >/dev/null 2>&1 || { echo "ERROR: terraform-docs is not installed"; exit 1; }
	@if [ ! -d "modules" ]; then \
		echo "No modules/ directory found yet."; \
		exit 0; \
	fi
	@for dir in modules/*/; do \
		[ -d "$$dir" ] || continue; \
		echo "==> Generating docs for $$dir"; \
		terraform-docs markdown table --output-file README.md --output-mode inject "$$dir"; \
	done

docs-check: ## Check that generated terraform-docs outputs are up to date
	@command -v terraform-docs >/dev/null 2>&1 || { echo "ERROR: terraform-docs is not installed"; exit 1; }
	@if [ ! -d "modules" ]; then \
		echo "No modules/ directory found yet."; \
		exit 0; \
	fi
	@for dir in modules/*/; do \
		[ -d "$$dir" ] || continue; \
		terraform-docs markdown table --output-file README.md --output-mode inject --output-check "$$dir"; \
	done

check-all: fmt-check validate test lint security secrets workflow-lint docs-check ## Run full offline validation suite
