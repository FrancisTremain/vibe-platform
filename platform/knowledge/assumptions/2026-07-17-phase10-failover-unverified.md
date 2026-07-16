---
status: resolved
confidence: low
times_cited: 0
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/environments/core/phase10-failover.tf]
---

# Phase 10 dual-proxy failover written but not verified against real AWS

Built: blue/green egress-proxy ECS services (one per AZ), a CloudWatch
alarm on blue's `RunningTaskCount` (via Container Insights, already
enabled on the cluster), a Route53 `CLOUDWATCH_METRIC` health check
watching that alarm, and Failover-routing-policy CNAME records for
`egress-proxy.dark-factory.internal` (the name apps already use via
`HTTP_PROXY`).

**Why "assumption" and not "resolved with confidence"**: I marked
confidence `low` deliberately. Everything here `terraform validate`s, but
I have not run it against real AWS — this repo hasn't applied anything
since the Phase 0 bootstrap (see
`2026-07-17-no-unsupervised-apply.md`), so I can't confirm: whether the
Container Insights metric name/dimensions are exactly right, whether a
`CLOUDWATCH_METRIC` health check on a private-DNS failover record
actually behaves the way I expect, or how long real failover takes in
practice.

**What decided this belongs in assumptions/, not open-questions/**: the
cost of being wrong is cheap and local — if the health check or alarm
dimensions are slightly off, `terraform apply` will either fail outright
(caught immediately) or produce a health check that always reports
healthy/unhealthy incorrectly (caught by the doc's own suggested
verification: stop blue's task, confirm DNS resolves to green). Neither
failure mode is silent or expensive; it just needs the real smoke test
the doc already asks for before this is trusted.

**Needs from you**: run that smoke test once this applies for real
(`aws ecs update-service --desired-count 0` on the blue service, confirm
`dig egress-proxy.dark-factory.internal` from inside the VPC resolves to
green within the alarm's evaluation window, i.e. ~2 minutes given
`period=60`, `evaluation_periods=2`).
