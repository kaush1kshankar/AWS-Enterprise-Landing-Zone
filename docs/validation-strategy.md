# Offline Validation Strategy

Because this repository is a production-inspired reference architecture that **must not provision live AWS infrastructure**, engineering confidence depends on rigorous, layered offline verification paired with strict honesty about what offline checks cannot prove.

---

## 1. Layered Verification Pyramid

| Layer | Tool / Command | What It Verifies Offline | AWS Credentials Required? |
| :--- | :--- | :--- | :--- |
| **1. Formatting & Hygiene** | `terraform fmt -check -recursive -diff` | Canonical HCL formatting across modules, stacks, and examples | No |
| **2. Syntax & Graph Validation** | `terraform init -backend=false` + `terraform validate` | Provider schema compliance, argument types, resource references, cyclic dependency detection | No |
| **3. Unit & Logic Testing** | `terraform test` (`mock_provider "aws" {}`) | Variable `validation` blocks, conditional resource counts, IAM/SCP JSON policy structure, CIDR logic, outputs, feature toggles | No |
| **4. Provider-Aware Linting** | `tflint --recursive` (with `tflint-ruleset-aws`) | Invalid AWS instance types/enums, deprecated arguments, unused declarations, naming conventions | No |
| **5. Static Security Scanning** | `checkov --directory . --framework terraform` | Encryption at rest/in transit, S3 public access blocks, KMS rotation, least-privilege IAM/SG checks, CloudTrail/Config/Flow Log hygiene | No |
| **6. Secret Detection** | `gitleaks detect --source . --no-git` | Accidental AWS keys, tokens, private keys, or non-synthetic credentials | No |
| **7. CI & Docs Integrity** | `actionlint`, `terraform-docs --output-check`, link checker | Valid GitHub Actions syntax, pinned actions, zero drift between Terraform I/O and module READMEs, zero broken doc links | No |

---

## 2. Status Classification Standard

To prevent ambiguity or overstated claims, every component and release tracks three separate verification dimensions:

1. **Implemented:** Files authored in the repository.
2. **Locally Validated:** Exact commands run and verified offline (explicitly noting if any tool was unavailable locally and deferred to CI).
3. **Cloud-Tested:** Explicitly marked **`Not Cloud-Tested`** across this repository by design.

---

## 3. Security Suppression Policy

Static security scanners (especially `Checkov`) occasionally emit findings that do not apply cleanly to a specific enterprise pattern (for example, S3 cross-region replication on a non-replicated reference bucket, or an explicit KMS key policy exception).

**Mandatory Rule:**
- Never add global blank ignores or unexplained inline `# checkov:skip=...` directives.
- Every suppression **must** include an inline justification explaining:
  1. Why the finding triggers.
  2. What compensating control or architectural trade-off justifies skipping it.
  3. Under what production condition an adopter should re-enable the check.

---

## 4. What Offline Validation Cannot Prove

Offline validation provides strong structural and security-posture assurance, but it **does not** substitute for staging-account integration testing before production rollout. Specifically, offline checks cannot verify:

- **AWS API Runtime Behavior & Eventual Consistency:** IAM role propagation delays, service-linked role auto-creation timing, or Organizations delegated-administrator registration races.
- **Account & Region Service Quotas:** Transit Gateway attachment limits, VPC endpoint limits, SCP attachment count limits (max 5 per target in live AWS), or opt-in region activation states.
- **Control Tower Runtime Drift:** Interaction with live Control Tower managed guardrails or pre-existing SCPs in a brownfield AWS Organization.
- **Data-Plane Packet Forwarding:** Live symmetric routing behavior through AWS Network Firewall or hybrid on-premises BGP/Direct Connect route propagation.

Any organization adopting this reference architecture into a live AWS environment should execute `terraform plan` and staged `terraform apply` against an isolated sandbox AWS Organization first.
