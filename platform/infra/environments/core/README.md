# environments/core — Phase 1 platform core

Provisioned once, shared by every app: VPC, ALB, ECS cluster, egress
proxy, DynamoDB governor/parked-tasks tables, CodeArtifact.

## Prerequisites

1. `platform/infra/environments/state-backend` applied (creates the S3
   state bucket this module's backend points at).
2. `platform/infra/bootstrap` applied (creates the `dark-factory-ci` OIDC
   role this should run under, going forward).
3. `domain_name` set in `terraform.tfvars` — see
   `platform/knowledge/open-questions/domain-name.md`. Nothing in this
   module plans/applies without it (ACM cert + Route53 + the ALB's HTTPS
   listener all depend on it).
4. The egress proxy's container image built and pushed once before the
   ECS service can actually run (task definition references `:latest` in
   the ECR repo this module creates) — `make proxy-image` once the root
   `Makefile` exists (Phase 7), or manually:
   ```
   aws ecr get-login-password --region ap-southeast-2 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.ap-southeast-2.amazonaws.com
   docker build -t <account-id>.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-egress-proxy:latest platform/infra/environments/core/proxy
   docker push <account-id>.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-egress-proxy:latest
   ```

## What's deliberately NOT here yet

- Per-app ECR repos / ECS services — that's `modules/app-blue-green`
  (Phase 2), invoked per app under `environments/apps/<name>/`.
- The Phase 3 escalation SQS queue and its EventBridge subscription to
  this module's `denied_domain` CloudWatch alarm — lives in
  `platform/governance`, wired via the `/platform/egress-proxy/denied-alarm-arn`
  SSM parameter this module publishes.
- The Phase 10 dual-proxy (blue/green) failover for the egress proxy —
  this module runs a single proxy task for now. See
  `platform/knowledge/open-questions/phase10-failover.md`.

## Cost-relevant deviations from the original design doc

See `platform/knowledge/assumptions/2026-07-17-interface-endpoints-day-one.md`
— ECR/CloudWatch Logs interface VPC endpoints (~$22-36/mo) are provisioned
now rather than deferred, because the deferred version doesn't actually
work (private-subnet Fargate tasks can't start without them, given no NAT
Gateway).
