# AWS Cost Assessment

## Current baseline

- One ECS Fargate Spot task is running behind an internet-facing Application Load Balancer.
- The assessed ECS task used 256 CPU units and 1024 MiB of memory. The Terraform defaults are temporarily increased to 1024 CPU units and 2048 MiB; this requires a reviewed apply and will increase Fargate CPU and memory costs.
- The service uses public subnets and a public task IP.
- The deployment workflow retains commit-specific tags plus the mutable `latest` tag.

The proposed Terraform defaults retain ECS application logs for 30 days and the 10 newest tagged ECR images, protect `latest` separately, and expire untagged images after one day. These settings require a reviewed manual apply; verify the live configuration rather than assuming they are already in effect. The tagged-image minimum is three distinct images, allowing two backups when they exist.

## Observed Cost Explorer data

The supplied exports cover June–November 2026, with the second export broken down by usage type. October is an outlier because of a Registrar charge and taxes; it should not be treated as recurring application infrastructure spend. The November usage details identify recurring EBS snapshot storage under EC2-Other, public IPv4 address charges under VPC, and ALB capacity/usage charges. They also show Fargate Spot CPU and memory usage, ECR timed storage, and Route 53 hosted-zone and DNS query charges. CloudWatch shows no charge in the export. Exact billing amounts are intentionally not recorded in this repository.

## Proposed priorities

Ranked from the latest month's usage details:

1. **Review EBS snapshots**: snapshot storage is a recurring EC2-Other charge and is the largest identified non-ALB usage. Inventory snapshots, owners, age, and backup policies; only remove snapshots confirmed unnecessary and approved for deletion. Deletion reduces recoverability, and savings may not equal stored snapshot size because snapshots can share incremental data.
2. **Review the ALB**: it remains the largest clearly identified application infrastructure charge. Compare against traffic and availability needs before replacing it; removal changes ingress/DNS and could take the service offline. Setting `desired_count=0` does not remove this charge.
3. **Review public IPv4 usage**: in-use public IPv4 addresses are a recurring VPC charge; idle-address charges are negligible in this export. Identify which resources own the addresses before considering a network redesign. Removing the task public IP would require alternate egress, potentially adding NAT cost, so do not assume it saves money.
4. **Review ECR storage**: the lifecycle policy may help, but verify image count, sizes, and required rollback depth before applying expiration.
5. **Review ECS utilization before right-sizing**: Fargate Spot CPU and memory are separately visible. Lower task resources only after reviewing CPU and memory utilization and confirming headroom.
6. **CloudWatch retention**: CloudWatch showed $0 in this export, so the 30-day retention default is a data-retention safeguard, not a demonstrated cost reduction. Export or forward logs before shortening retention further.
7. **Budget alerts**: add a monthly AWS Budget and alert contacts. This will surface unexpected spend but does not reduce it directly.

The export identifies billed usage types but does not identify resource IDs, snapshot ownership, traffic, or ECS utilization. Do not treat the line items as a forecast or assume the full month reflects current resource configuration.

## Review and apply

For the next pass, inspect EBS snapshots in the account and map public IPv4 addresses to their resources. Compare with ECS CPU/memory utilization, CloudWatch Logs ingestion/storage, ECR image storage, ALB usage, Route 53, and data transfer. Rank changes only after matching those metrics to observed costs and traffic.

All infrastructure changes must be reviewed in a Terraform plan and applied manually through the approval-gated apply workflow. Export logs and confirm rollback-image needs before tightening either retention policy. Do not scale to zero or destroy infrastructure without explicit approval.
