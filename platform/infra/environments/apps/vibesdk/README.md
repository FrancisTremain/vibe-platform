# environments/apps/vibesdk — Phase 3 actor-model spike

Not the full vibesdk migration — see
[vibesdk's docs/aws-migration-design.md](https://github.com/FrancisTremain/vibesdk/blob/main/docs/aws-migration-design.md)
for the whole design. This directory provisions only what Phase 3 (the
actor-model spike) needs: a WebSocket API, a Lambda function invoked per
message, and the two DynamoDB tables the design's actor model depends on
(per-session state with an optimistic lock, and WebSocket connection
routing).

Deliberately excludes the shared VPC/ALB/ECS cluster from
`environments/core` — this Lambda doesn't need them (see `main.tf`).
Sandbox provisioning (on-demand ECS `RunTask`) and the rest of the
migration come in later phases, once this spike answers whether
Lambda-per-message rehydration latency holds up under realistic session
state sizes.

## Status

Not applied. Not validated with `terraform validate`/`fmt` — no
`terraform` binary was available in the environment this was written in.
Needs both, plus human review per `platform/infra/CLAUDE.md`'s standing
rule (security/network/IAM changes always need human review at
PR-merge), before any apply.

`var.lambda_package_s3_bucket` / `var.lambda_package_s3_key` have no
defaults — there's no CI pipeline yet to build and upload
`vibesdk/aws/actor-spike`'s handler. Set them once one exists.

## What this measures

The open question this spike exists to answer (per the design doc): can
a Lambda invoked fresh per WebSocket message — no standing worker process
holding session state in memory — rehydrate a realistic session's state
from DynamoDB/S3, apply a mutation, and respond within an acceptable
latency budget? That's the actor model's biggest unresolved risk in the
design doc, and this is the smallest thing that can test it in isolation
before porting `CodeGeneratorAgent` for real.
