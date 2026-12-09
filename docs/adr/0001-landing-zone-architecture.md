# ADR-0001: Enterprise Landing Zone Architecture, Stack Boundaries, and Terraform Toolchain

- **Status:** Accepted
- **Date:** 2026-12-08
- **Decision Makers:** Lead Cloud Infrastructure Architect
- **Scope:** Overall repository structure, AWS multi-account layout, Terraform version/provider strategy, and offline validation model

---

## Context

Designing an enterprise AWS Landing Zone requires balancing security isolation, operational maintainability, AWS service quotas, and cost transparency. Single-state monolithic Terraform repositories create excessive blast radius and lock contention across governance, security, networking, and workload teams. Conversely, over-fragmenting into dozens of micro-states or introducing third-party wrapper tools (such as Terragrunt) adds cognitive overhead and obscures native Terraform behavior.

Additionally, this project is an open-source reference architecture that must remain strictly offline-verifiable without provisioning live AWS resources or requiring AWS credentials in default CI workflows.

---

## Decision

### 1. Multi-Account Organizational Hierarchy
Adopt the AWS Well-Architected multi-account baseline with four top-level OUs beneath the Management account:
- **Security OU:** `Log Archive` and `Security Tooling` accounts.
- **Infrastructure OU:** `Network` and `Shared Services` accounts.
- **Workloads OU:** `Production` and `Non-Production` workload accounts.
- **Sandbox OU:** Extensible isolated sandbox account tier.

### 2. Native Terraform Root Stacks Separated by Account & Lifecycle Boundary
Organize infrastructure into:
- `modules/`: Reusable, independently testable modules with narrow, well-validated interfaces.
- `stacks/`: Nine ordered root configurations (`00-bootstrap` through `08-workloads-nonprod`) aligned to AWS account and blast-radius boundaries.
- `examples/`: Self-contained reference compositions demonstrating realistic usage patterns offline.

We intentionally use **native Terraform** without wrapper frameworks (Terragrunt, CDKTF) so that every backend configuration, provider alias, and dependency boundary is directly inspectable by standard tools (`terraform`, `tflint`, `checkov`).

### 3. Terraform & Provider Version Baseline
- **Terraform:** `>= 1.11.0, < 2.0.0`
  - Enables Generally Available (GA) S3 native state locking (`use_lockfile = true`), eliminating the deprecated DynamoDB state-lock table pattern.
  - Supports native `terraform test` (`*.tftest.hcl`) with `mock_provider` blocks for offline unit testing.
- **AWS Provider (`hashicorp/aws`):** Pin explicit major/minor constraints per module and root stack (targeting modern v6.x in root stacks and verifying schema compatibility on every milestone). Retain explicit cross-account `provider` aliases (`assume_role`) for multi-account stacks so cross-account trust boundaries remain explicit and auditable.

### 4. Control Tower Coexistence Model
Default to standalone Terraform-managed AWS Organizations for completeness, while designing `modules/organizations` and `modules/scp-library` with explicit toggles and documentation so adopters using AWS Control Tower can consume the security, identity, and networking stacks without resource ownership conflicts.

### 5. Offline-First DevSecOps Validation
All default local (`make check-all`) and CI checks must pass with zero AWS credentials via formatting checks, `terraform init -backend=false`, `terraform validate`, mocked `terraform test`, `TFLint`, `Checkov`, `Gitleaks`, `actionlint`, and `terraform-docs` consistency checks.

---

## Consequences

### Positive
- Clear blast-radius boundaries between Management, Security, Network, Shared Services, and Workload states.
- Zero legacy DynamoDB locking resources to maintain or pay for across state backends.
- High signal-to-noise offline verification via mocked `terraform test` and static security scanning.
- Clean adoption path for both standalone AWS Organizations and AWS Control Tower environments.

### Trade-Offs & Limitations
- **Cross-Stack Coordination:** Splitting into nine stacks requires explicit deployment sequencing and input/remote-state wiring between stacks (documented in `docs/deployment-guide.md`).
- **Offline Mock Ceiling:** Mocked providers cannot catch AWS runtime API errors, IAM eventual consistency delays, or service-linked role propagation timing. These limitations are documented explicitly in [docs/validation-strategy.md](../validation-strategy.md).
- **Terraform 1.11+ Requirement:** Consumers on older Terraform versions (`< 1.10`) cannot use `use_lockfile = true` and would need to adjust the backend block.

---

## Alternatives Considered

1. **Single Monolithic Root Configuration:** Rejected due to unacceptable blast radius (a workload change risking Organizations/SCP state), cross-account provider sprawl, and slow plans.
2. **Terragrunt Orchestration:** Rejected to avoid introducing an external wrapper dependency and to keep native Terraform state/provider mechanics transparent for portfolio review.
3. **S3 + DynamoDB Remote State Locking:** Rejected because Terraform 1.11 promoted S3 native locking (`use_lockfile = true`) to GA and deprecated `dynamodb_table`.
