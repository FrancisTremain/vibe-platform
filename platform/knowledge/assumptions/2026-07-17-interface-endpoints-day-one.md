---
status: resolved
confidence: high
times_cited: 0
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/environments/core/vpc.tf]
---

# Decision: provision ECR/CloudWatch Logs interface VPC endpoints from day one, not deferred

The build doc's Phase 1 says to "hold off on paid interface endpoints
(ECR, CloudWatch Logs, CodeArtifact) until Cost Explorer shows NAT/proxy
data-processing charges to those specific services exceeding the
~$22-36/month fixed cost of adding them" — implying private-subnet ECS
tasks would otherwise reach those AWS APIs some other way in the
meantime.

**What I found**: there isn't another way, with the architecture as
specified. Private subnets have no NAT Gateway and no default route (by
design — that's the whole egress-control point). The egress proxy is
described as an application-layer Squid proxy that tasks reach via
`HTTP_PROXY`/`HTTPS_PROXY` env vars — that only helps traffic the
*application itself* initiates and knows to proxy (agent calls to
`github.com`, `api.anthropic.com`). It does nothing for the
Fargate-agent-level ECR image pull or CloudWatch Logs delivery that
happens before/around the container's own code runs and isn't
proxy-aware. Without a route to those APIs, ECS tasks in the private
subnets can't start at all: no image, no logs.

**What I decided**: provision `ecr.api`, `ecr.dkr`, and `logs` interface
VPC endpoints now, in `environments/core/vpc.tf`, rather than waiting for
cost data that would never accumulate (nothing would run to generate
it). This is the ~$22-36/mo the doc already anticipated — just incurred
from day one instead of "later," because "later" as written isn't
reachable.

**Why not reconsider the architecture instead** (e.g. add a real NAT
Gateway): rejected — that's strictly more expensive than the interface
endpoints and the doc explicitly prioritizes avoiding NAT Gateway cost.
The endpoints are the cheaper fix for the same gap.

**Confidence this needed a decision at all rather than being obviously
correct**: high that endpoints are necessary; this is a factual gap in
the original sequencing, not a preference call. Logged as an assumption
rather than an open-question because the fix is cheap, standard, and
easily reversible (delete the endpoints later if a different egress
architecture replaces this one) — not because it's a trivial decision.

**How to reverse if you disagree**: delete the three
`aws_vpc_endpoint.ecr_api` / `ecr_dkr` / `logs` resources; you'd then
need some other path (real NAT, or move these tasks to public subnets
with public IPs and tighter security-group-only egress control, giving
up the "proxy is the only egress path" invariant) for the cluster to
function.
