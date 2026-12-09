# Enterprise AWS Landing Zone — Architecture Overview

This document defines the target architecture for the **Enterprise AWS Landing Zone** reference implementation. Detailed subsystem documentation (governance, identity, network topology, threat model, and deployment sequencing) will be expanded incrementally as each milestone is implemented.

---

## 1. Design Principles

1. **Blast-Radius Containment via Account Boundaries:** Workloads, security tooling, audit logs, shared networking, and organization management are isolated into dedicated AWS accounts rather than relying solely on IAM policies within a single account.
2. **Defense in Depth:** Preventative guardrails (SCPs, IAM trust boundaries, S3 Public Access Block, security groups) are paired with detective controls (CloudTrail, GuardDuty, Security Hub, AWS Config, VPC Flow Logs).
3. **Least-Privilege Federation Without Static Keys:** Human access uses AWS IAM Identity Center; CI/CD automation uses short-lived GitHub Actions OIDC credentials; zero long-lived IAM user access keys are provisioned.
4. **Explicit Network Segmentation & Deterministic Routing:** Production and Non-Production spokes are strictly isolated at the Transit Gateway route table layer. Outbound internet egress is centralized, with inline AWS Network Firewall inspection toggleable via configuration.
5. **Account-Aligned Terraform State Boundaries:** Terraform root configurations are split into ordered `stacks/` aligned to organizational and account boundaries to minimize blast radius, enable independent lifecycle management, and enforce clear dependency sequencing.
6. **Honest Offline Verifiability:** Every module and stack is designed for offline validation (`terraform validate`, mocked `terraform test`, `TFLint`, `Checkov`) without requiring live cloud provisioning.

---

## 2. Multi-Account & Organizational Unit Architecture

```mermaid
flowchart TD
  Root["AWS Organizations Root"]
  Mgmt["Management Account (111111111111)\nOrganizations, SCPs, Tag Policies,\nOrg CloudTrail, Budgets, Identity Center"]

  Root --- Mgmt
  Root --> SecOU["Security OU"]
  Root --> InfraOU["Infrastructure OU"]
  Root --> WorkOU["Workloads OU"]
  Root --> SandOU["Sandbox OU"]

  SecOU --> LogArc["Log Archive (222222222222)\nImmutable Audit & Network Logs"]
  SecOU --> SecTool["Security Tooling (333333333333)\nGuardDuty, Security Hub, Config Aggregator"]

  InfraOU --> Net["Network (444444444444)\nTransit Gateway, Egress & Inspection"]
  InfraOU --> Shared["Shared Services (555555555555)\nRoute 53 Resolver & Interface Endpoints"]

  WorkOU --> Prod["Prod Workload (666666666666)\nProduction Spoke VPC"]
  WorkOU --> NonProd["Non-Prod Workload (777777777777)\nNon-Production Spoke VPC"]

  SandOU --> Sand["Sandbox Account Pattern (888888888888)\nIsolated Experimentation & Tight Budgets"]
```

*(All account IDs above are synthetic placeholder values used consistently across examples and tests.)*

### Account Responsibilities

| OU | Account | Primary Role | Workloads Allowed? |
| :--- | :--- | :--- | :--- |
| Root | **Management** | Billing, Organizations hierarchy, SCP/Tag Policy management, Delegated Admin registration, Organization CloudTrail, AWS Budgets | No |
| Security | **Log Archive** | Write-once/centralized KMS-encrypted storage for CloudTrail, AWS Config, VPC Flow Logs, and S3 access logs | No |
| Security | **Security Tooling** | Delegated administrator for GuardDuty, Security Hub, and AWS Config Organization Aggregator | Security tooling only |
| Infrastructure | **Network** | Hub Transit Gateway, segmented route tables, AWS RAM sharing, centralized Egress VPC, optional AWS Network Firewall | Network infrastructure only |
| Infrastructure | **Shared Services** | Route 53 Resolver inbound/outbound endpoints, forwarding rules, Private Hosted Zones, centralized Interface VPC Endpoints | Shared platform services only |
| Workloads | **Production** | Production application spoke VPC connected to isolated `production` TGW route table | Production workloads |
| Workloads | **Non-Production** | Dev/staging/QA spoke VPC connected to isolated `non_production` TGW route table | Non-production workloads |
| Sandbox | **Sandbox** | Experimentation accounts with strict regional/service SCPs and aggressive AWS Budgets thresholds | Ephemeral sandboxes |

---

## 3. Terraform-Managed Organizations vs. AWS Control Tower Coexistence

A common failure mode in enterprise landing zones is **split-brain ownership**, where both AWS Control Tower and Terraform attempt to manage the same Organizations resources. This reference architecture explicitly documents both operating modes:

| Resource / Capability | Standalone Terraform Mode *(Default Reference)* | AWS Control Tower Coexistence Mode |
| :--- | :--- | :--- |
| **Root Organization & Core OUs** | Managed by `modules/organizations` | Owned by Control Tower (Terraform reads via `data` sources or toggles creation off) |
| **Account Vending** | Managed by `modules/organizations` (`close_on_deletion = false`) | Owned by Control Tower Account Factory / AFT |
| **Baseline Guardrails** | Managed by `modules/scp-library` | Control Tower Managed Controls + custom non-overlapping SCPs only |
| **Log Archive & Audit Accounts** | Created & configured by Terraform stacks | Created by Control Tower; Terraform configures supplemental buckets/policies only where non-conflicting |
| **Transit Gateway, DNS, Endpoints, Spoke VPCs** | Managed by Terraform stacks (`05`–`08`) | Managed by Terraform stacks (`05`–`08`) — identical in both modes |
| **IAM Identity Center Permission Sets** | Managed by `stacks/04-identity` | Managed by `stacks/04-identity` (avoiding Control Tower default permission set overwrites) |

Detailed coexistence rules and module feature flags are documented in `docs/governance-architecture.md` and `docs/adr/0003-scp-guardrails-and-control-tower-boundaries.md`.

---

## 4. Network Architecture Principles

1. **Non-Overlapping RFC 1918 Address Plan (Example Baseline):**
   - `10.0.0.0/16` — Network Hub (Egress / Inspection VPC)
   - `10.1.0.0/16` — Shared Services VPC (Route 53 Resolver + Interface Endpoints)
   - `10.16.0.0/16` — Production Workload Spoke VPC
   - `10.32.0.0/16` — Non-Production Workload Spoke VPC
   - All CIDRs are fully parameterized and validated via Terraform input constraints.
2. **Transit Gateway Segmentation:**
   - Default route table association and propagation are disabled.
   - Four explicit TGW route tables: `production`, `non_production`, `shared_services`, and `inspection_egress`.
   - `production` and `non_production` route tables explicitly exclude each other (with optional blackhole routes as defense-in-depth).
3. **Centralized Egress & Optional Inspection:**
   - Spoke VPCs contain no Internet Gateways or NAT Gateways; `0.0.0.0/0` routes to the Transit Gateway.
   - When `enable_network_firewall = true`, TGW attachment **Appliance Mode** is enabled on the Inspection VPC attachment to ensure symmetric AZ-pinned return paths through stateful AWS Network Firewall endpoints.
   - When `enable_network_firewall = false`, spoke egress routes directly through multi-AZ NAT Gateways in the Network Hub Egress VPC, saving Network Firewall hourly/data charges while retaining centralized egress IP control.
4. **Centralized DNS & AWS API Access:**
   - Shared Services hosts centralized Interface VPC Endpoints (SSM, KMS, STS, CloudWatch Logs, ECR) fronted by Private Hosted Zones shared across spoke VPCs, avoiding redundant per-VPC endpoint hourly fees.
   - Gateway Endpoints (S3, DynamoDB) remain deployed inside each spoke VPC since they incur zero hourly cost and keep heavy object traffic off the Transit Gateway.

---

## 5. Security, Compliance & Identity Summary

- **Preventative Controls:** SCP library (deny root usage, enforce IMDSv2, prevent disabling S3 public access block, restrict allowed regions with global service exemptions, protect security/logging roles and trails, prevent leaving organization).
- **Detective Controls:** Multi-region Organization CloudTrail with log file validation and KMS encryption; GuardDuty delegated to Security Tooling; Security Hub (AWS FSBP & CIS) delegated to Security Tooling; AWS Config recording across accounts with an Organization Aggregator in Security Tooling; VPC Flow Logs delivered centrally to Log Archive.
- **Identity & Trust Boundaries:** IAM Identity Center provides four least-privilege permission sets (`Administrator`, `Developer`, `SecurityAuditor`, `ReadOnly`). Automation uses GitHub Actions OIDC with strict repository/environment subject claims and cross-account IAM roles enforcing `aws:PrincipalOrgID`.

---

## 6. Ordered Root Stack Architecture

To prevent circular dependencies and isolate failure domains, root configurations are separated into nine ordered stacks (`stacks/00-bootstrap` through `stacks/08-workloads-nonprod`):

```mermaid
flowchart LR
  S00["00-bootstrap\nRemote State S3"] --> S01["01-organization\nOUs, Accounts, SCPs,\nOrg CloudTrail"]
  S01 --> S02["02-log-archive\nKMS & Central Logs"]
  S02 --> S03["03-security-tooling\nGuardDuty, SecHub,\nConfig Aggregator"]
  S01 --> S04["04-identity\nIdentity Center,\nRoles, OIDC"]
  S02 --> S05["05-network-hub\nTGW, RAM, Egress,\nOptional Firewall"]
  S05 --> S06["06-shared-services\nDNS Resolver &\nVPC Endpoints"]
  S06 --> S07["07-workloads-prod\nProd Spoke + Budgets"]
  S06 --> S08["08-workloads-nonprod\nNon-Prod Spoke + Budgets"]
```

Cross-stack outputs are designed to be passed explicitly via variables or `terraform_remote_state` data sources with read-only S3 state access scoped to the consuming stack.
