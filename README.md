# Enterprise AWS Landing Zone (Reference Architecture)

> **Reference Implementation Notice:** This repository is a production-inspired, open-source **Enterprise AWS Landing Zone** reference architecture developed incrementally with Terraform and DevSecOps automation. **No live AWS resources are provisioned**, and default CI/local validation workflows operate completely offline without AWS credentials.

## Overview

This project demonstrates enterprise-scale AWS multi-account design, preventative and detective security governance, segmented hub-and-spoke networking, federated identity management, reusable Terraform engineering, and automated offline DevSecOps validation.

### Verification & Scope Status
- **Repository Phase:** Architecture & baseline design established; reusable Terraform modules and root stacks are implemented incrementally across layers.
- **Explicit Non-Goals:** Live AWS provisioning, application workload deployments, and third-party Terraform wrapper frameworks (such as Terragrunt).
- **Cloud Deployment Status:** **Not Cloud-Tested (By Design)** — validated exclusively through offline static analysis, schema validation, and mocked Terraform tests.

---

## High-Level Architecture

```mermaid
flowchart TB
  subgraph Org["AWS Organizations (Management Account)"]
    Mgmt["Management Account\nOrganizations, SCPs, Tag Policies,\nOrg CloudTrail, Budgets, Identity Center"]
  end

  subgraph SecOU["Security OU"]
    LogArc["Log Archive Account\nCentral KMS-Encrypted S3 Logs\n(CloudTrail, Config, Flow Logs)"]
    SecTool["Security Tooling Account\nDelegated Admin: GuardDuty,\nSecurity Hub, Config Aggregator"]
  end

  subgraph InfraOU["Infrastructure OU"]
    NetHub["Network Account\nTransit Gateway Hub, RAM Share,\nCentral Egress + Optional Network Firewall"]
    SharedSvc["Shared Services Account\nRoute 53 Resolver, Private Hosted Zones,\nCentralized Interface VPC Endpoints"]
  end

  subgraph WorkOU["Workloads OU"]
    Prod["Production Account\nIsolated Spoke VPC (Prod TGW RT)"]
    NonProd["Non-Production Account\nIsolated Spoke VPC (Non-Prod TGW RT)"]
  end

  subgraph SandOU["Sandbox OU"]
    Sandbox["Sandbox Accounts (Extensible)\nStrict Cost & SCP Guardrails"]
  end

  Mgmt --> SecOU
  Mgmt --> InfraOU
  Mgmt --> WorkOU
  Mgmt --> SandOU

  Prod <-->|"TGW (Prod RT)"| NetHub
  NonProd <-->|"TGW (Non-Prod RT)"| NetHub
  SharedSvc <-->|"TGW (Shared RT)"| NetHub
  Prod -.->|"DNS & Private Endpoints"| SharedSvc
  NonProd -.->|"DNS & Private Endpoints"| SharedSvc
  Mgmt -.->|"Org Audit Logs"| LogArc
  NetHub -.->|"VPC Flow & Firewall Logs"| LogArc
  SecTool -.->|"Aggregated Findings & Compliance"| LogArc
```

For deep-dive details on account boundaries, AWS Control Tower coexistence, network segmentation, and deployment sequencing, see [docs/architecture.md](docs/architecture.md).

---

## Architectural Pillars

| Pillar | Architecture & Capabilities |
| :--- | :--- |
| **Multi-Account Governance** | AWS Organizations OUs, account definitions, Tag Policies, preventative SCP library, AWS Control Tower coexistence boundaries |
| **Centralized Security & Audit** | KMS CMK foundations, immutable Log Archive S3 buckets, Org CloudTrail, GuardDuty & Security Hub delegated admin, AWS Config aggregation, account S3 Public Access Block |
| **Identity & Trust Boundaries** | IAM Identity Center permission sets (`Administrator`, `Developer`, `SecurityAuditor`, `ReadOnly`), cross-account IAM roles, GitHub Actions OIDC, break-glass runbook |
| **Hub-and-Spoke Networking** | Reusable multi-AZ VPC module, Transit Gateway with segmented route tables, AWS RAM sharing, centralized egress, optional AWS Network Firewall, Route 53 Resolver, centralized VPC endpoints, VPC Flow Logs |
| **Terraform & DevSecOps** | Terraform `>= 1.11` with native S3 state locking (`use_lockfile = true`), mocked `terraform test`, `TFLint`, `Checkov`, `Gitleaks`, `terraform-docs`, `actionlint`, offline GitHub Actions CI |
| **Security & Operations Docs** | ADRs, STRIDE threat model, security control matrix, deployment sequencing guide, cost analysis, operational runbooks |

---

## Repository Structure

```text
.
├── README.md                       # Architecture overview and quickstart
├── Makefile                        # Standardized offline validation commands
├── docs/
│   ├── architecture.md             # High-level landing zone architecture
│   ├── validation-strategy.md      # Offline testing & static analysis methodology
│   ├── cost-considerations.md      # Realistic AWS cost drivers & optimization levers
│   └── adr/
│       └── 0001-landing-zone-architecture.md
├── modules/                        # Reusable, independently testable Terraform modules
├── stacks/                         # Account-boundary root Terraform stacks
├── examples/                       # Self-contained offline reference examples
└── scripts/                        # Offline validation helper scripts
```

---

## Documentation Index

- [Architecture Overview](docs/architecture.md)
- [ADR-0001: Enterprise Landing Zone Architecture & Stack Boundaries](docs/adr/0001-landing-zone-architecture.md)
- [Offline Validation Strategy](docs/validation-strategy.md)
- [AWS Cost Considerations](docs/cost-considerations.md)

---

## Local Offline Verification

All validation targets run without AWS credentials:

```bash
make help          # List available targets
make check-tools   # Verify local DevSecOps tool versions
make check-all     # Run fmt, validate, mocked tests, tflint, checkov, gitleaks, actionlint, docs-check
```

See [docs/validation-strategy.md](docs/validation-strategy.md) for required tool versions and the explicit boundary between offline validation and live cloud testing.
