# AWS Cost Considerations & FinOps Architecture

Enterprise landing zones carry a non-trivial **fixed baseline monthly cost**, driven primarily by always-on centralized networking appliances and security telemetry rather than compute workloads. Understanding these cost drivers upfront prevents bill shock and guides which optional modules to enable in smaller or non-production environments.

> **Pricing Disclaimer:** All cost figures below are **order-of-magnitude architectural estimates** based on standard US East (`us-east-1`) on-demand AWS pricing models for planning purposes only. They are not live AWS Cost Explorer benchmarks, and actual costs vary by region, data volume, AZ count, and AWS pricing updates.

---

## 1. Primary Cost Drivers by Architectural Layer

### Governance & Identity (Low Fixed Cost)
| Service | Pricing Dimension | Relative Cost Impact |
| :--- | :--- | :--- |
| **AWS Organizations & SCPs** | Free | Negligible (`$0`) |
| **AWS IAM & IAM Identity Center** | Free | Negligible (`$0`) |
| **AWS RAM** | Free (underlying resource charges apply) | Negligible (`$0`) |
| **AWS Budgets** | First 2 action-free budgets free; minimal per-budget fee beyond | Very Low |

### Security, Audit & Compliance (Usage-Driven)
| Service | Pricing Dimension | Relative Cost Impact |
| :--- | :--- | :--- |
| **AWS KMS (CMKs)** | Per CMK per month (`~$1/key/month`) + API requests | Low |
| **Organization CloudTrail** | First management-event copy free; data events & Insights billed per event | Low (management) / Medium–High (data events) |
| **Central Log Archive S3** | Storage GB-month + PUT/GET requests; mitigated via lifecycle tiering (Glacier Instant/Deep Archive) | Low–Medium (scales with log volume) |
| **AWS Config** | Per configuration item recorded + per rule evaluation | **Medium–High** (can spike with ephemeral containers/ENIs if unmonitored) |
| **Amazon GuardDuty** | Analyzed CloudTrail events, VPC Flow Logs, DNS logs, plus optional S3/EKS/RDS/Malware protections | Medium (scales with traffic & protection add-ons) |
| **AWS Security Hub** | Per security check + finding ingestion events | Low–Medium |

### Centralized Networking (Highest Fixed Baseline Cost)
| Service | Pricing Dimension | Relative Cost Impact |
| :--- | :--- | :--- |
| **AWS Transit Gateway** | Per VPC attachment-hour (`~$0.05/hr` = `~$36/attachment/month`) + per-GB data processing (`~$0.02/GB`) | **Medium–High** |
| **Multi-AZ NAT Gateways (Egress VPC)** | Per NAT Gateway-hour (`~$0.045/hr` = `~$33/AZ/month`) + per-GB data processing (`~$0.045/GB`) | **Medium** (2–3 AZs = `~$66–$100/month` fixed) |
| **AWS Network Firewall *(Optional)*** | Per firewall endpoint-hour (`~$0.395/hr` = `~$288/AZ/month`) + per-GB inspection (`~$0.065/GB`) | **Very High** (2 AZs ≈ `~$575+/month` before traffic) |
| **Interface VPC Endpoints (PrivateLink)** | Per endpoint per AZ-hour (`~$0.01/hr` = `~$7.30/endpoint/AZ/month`) + per-GB data | **Medium** (centralizing in Shared Services avoids multiplying across every spoke VPC) |
| **Route 53 Resolver Endpoints** | Per ENI-hour (`~$0.125/hr` = `~$91/ENI/month`; min 2 ENIs per endpoint = `~$182/month`) | **High** (only enable if hybrid/on-prem DNS forwarding is required) |
| **Gateway VPC Endpoints (S3 & DynamoDB)** | Free (`$0/hour`, `$0/GB`) | Free — always enabled per spoke VPC |

---

## 2. Built-In Cost Optimization Levers in This Architecture

This landing zone incorporates explicit architectural toggles so teams can dial fixed costs to match security and scale requirements:

1. **Optional Inline Network Firewall (`enable_network_firewall`):** Disabled or explicitly toggleable so smaller organizations or sandbox builds avoid `~$575–$865/month` in fixed multi-AZ firewall endpoint charges while retaining centralized NAT egress.
2. **Centralized Interface VPC Endpoints in Shared Services:** Deploying 8 Interface Endpoints across 2 AZs in one Shared Services VPC costs `~16 endpoint-AZs` instead of multiplying across every workload VPC.
3. **Per-Spoke Gateway Endpoints for S3/DynamoDB:** Keeps high-volume S3/DynamoDB traffic local to each spoke VPC at `$0` instead of paying Transit Gateway + NAT Gateway per-GB processing fees.
4. **Scoped AWS Config Global Resource Recording:** Records global IAM resources in **one primary region only** to prevent duplicate multi-region Config item billing.
5. **S3 Log Lifecycle Policies:** Transitions Log Archive objects automatically to lower-cost storage tiers (e.g., S3 Standard-IA -> Glacier Instant Retrieval / Deep Archive) while preserving audit retention windows.
6. **Optional Route 53 Resolver Inbound/Outbound Endpoints:** Toggleable so environments without on-premises/hybrid DNS do not pay for idle Resolver ENIs.
7. **Proactive FinOps Guardrails:** `modules/budgets` enforces configurable monthly actual and forecasted spend alerts per workload/sandbox account.

---

## 3. Reference Cost Profiles (Illustrative)

| Deployment Profile | Enabled Networking & Security Features | Primary Fixed Cost Drivers |
| :--- | :--- | :--- |
| **Profile A — Governance & Security Only** | Organizations, SCPs, Identity Center, Log Archive, Org CloudTrail, GuardDuty, Security Hub, AWS Budgets | KMS keys, S3 logs, GuardDuty/Security Hub usage (minimal fixed floor) |
| **Profile B — Centralized Egress Hub (No Firewall)** | Profile A + TGW + 2-AZ Egress NAT Gateways + Centralized Interface Endpoints (no Network Firewall, no hybrid Resolver ENIs) | TGW attachments, 2 NAT Gateways, centralized Interface Endpoints, AWS Config |
| **Profile C — Full Enterprise Inspection & Hybrid DNS** | Profile B + 2–3 AZ AWS Network Firewall + Route 53 Inbound/Outbound Resolver Endpoints | Network Firewall endpoints, Resolver ENIs, TGW + NAT Gateways, GuardDuty add-ons |
