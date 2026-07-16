# Dark Factory Platform — Build Handoff (Claude Code native)

## Mission
Build a reusable, cost-optimized AWS platform that hosts multiple apps ("app factories") behind isolated blue/green environments, with AI agents that develop, deploy, monitor, and self-heal those apps — governed by a token budget, an escalation chain of command, and a shared knowledge base that gets smarter over time.

This version uses only core Claude Code functionality — `/goal`, permission modes, `CLAUDE.md`, and headless `-p` mode — no external orchestrator.

## Correction from an earlier draft of this project
An earlier pass claimed `/goal` uses a separate evaluator model to independently verify completion, unlike gnhf's self-reported conditions. Checking Claude Code's actual documentation, that's not accurate as stated — `/goal` gets its rigor from the *condition being mechanically falsifiable* (a command with an exit code, a line count, a string match that Claude itself runs and checks), not from an architecturally separate evaluator. That's a real and useful distinction from a vague self-report, but it's a discipline you get by writing the condition well, not a guarantee built into the feature. Every goal condition below is written accordingly — named command, named scope, an added invariant — and the verification-artifact requirement from the earlier design is kept anyway as a second layer, since a mechanical check can still be gamed by an agent under pressure to make it pass.

## Non-negotiable constraints
- **Single AWS account.** No cross-account split — not worth the IAM/billing overhead at this scale.
- **Cost is king.** Prefer serverless/scale-to-zero over always-on. Fargate Spot over EC2. DynamoDB on-demand over provisioned. Single NAT path via the merged proxy (see Phase 1), not a separate NAT Gateway. No paid SaaS tier unless explicitly justified below.
- **Terraform for everything.** Separate state per app (S3 backend, key = `apps/<name>/terraform.tfstate`). Platform-core state is separate from every app's state.
- **Every security/design-boundary widening decision requires a human.** Agents operate freely inside the fence; only a human moves the fence. This applies recursively: app agents escalate to the platform agent, the platform agent escalates security/design decisions to a human — no auto-approve path for that category, ever.
- **Everything is tagged `Project=dark-factory`**, applied automatically via the Terraform AWS provider's `default_tags` block. App-scoped resources additionally carry `app_name`. No resource is created untagged. `terraform destroy`/`-auto-approve` may never target anything outside this tag; the default VPC is never touched.
- **The build credentials are mechanically scoped, not just instructed.** The IAM identity Claude Code runs under during the build carries an explicit `Deny` on any action against resources lacking the `Project=dark-factory` tag. "Don't touch prod" is enforced by policy, not by a sentence in a prompt.

## Phase 0 — Human bootstrap (cannot be automated — do this yourself, before any Claude Code session)

1. Confirm which AWS account is the build target and that it has no pre-existing production workloads.
2. Create the IAM policy described above (deny outside `Project=dark-factory`) and a role for the first bootstrap apply, using your own root/admin credentials — this first apply is what creates the OIDC provider every *subsequent* apply uses instead of static keys.
3. Run `terraform apply` for just enough of Phase 1 to create the GitHub OIDC provider and its IAM role (the one apply that isn't done via OIDC, because OIDC doesn't exist yet).
4. In the GitHub organization/account settings, create the GitHub App referenced in Phase 9.6 by hand (permissions: `contents:write`, `pull_requests:write`, `issues:write`, repository access scoped to the platform repos). Install it, generate its private key, store the key in SSM Parameter Store. This cannot be done by an agent — GitHub App creation requires a human in the console.
5. `claude auth login` (or set `ANTHROPIC_API_KEY` if running headless from a CI environment rather than your own machine) in each repo you'll work in.
6. Confirm your account is eligible for Claude Code's `auto` permission mode (see Execution model below) before relying on it — if not, plan to use `acceptEdits` + a scoped `--allowedTools` list instead.
7. Only after 1–6: begin the sessions below.

## Repo topology

Claude Code operates within one directory/repo context per session, same practical constraint as any single-agent tool — it doesn't span repos in one invocation. The phases below map to **three repos**, plus per-app repos created later:

| Repo | Contains | Phases |
|---|---|---|
| `platform-infra` | `modules/app-blue-green/`, `environments/core/`, `environments/apps/` — all Terraform, including the KMS key + token-minting Lambda for the canary force-header (9.1), the landing-page footnote (Phase 8), and the platform-level failover for the egress proxy (Phase 10) | 1, 2, 4, 5, 8, 9.1, 9.9, 10 |
| `platform-governance` | Escalation issue templates, `CONTRIBUTING.md` schema, CODEOWNERS, WAF ACL (references `platform-infra`'s resources via SSM parameter lookup, never raw remote state), OIDC federation, both GitHub Apps | 3, 9.2–9.8, 9.10 |
| `platform-knowledge` | The LLM wiki (`inbox/`, `patterns/`, etc.) and its distillation Lambda source | 6 |
| per-app repos | Created as needed once an app idea arrives — not part of the overnight build | (later) |

Every cross-repo reference goes through SSM Parameter Store lookups, never raw remote state.

## Execution model — Claude Code native

**Token pool**: headless (`-p`) invocations draw from the same category as any programmatic/unattended usage — separate from the 5-hour interactive window you'd use typing into Claude Code yourself. Budget accordingly (`--max-budget-usd` below), and remember it's the *same* monthly pool the deployed dark factory's own runtime governor (Phase 4) will draw from once live. This has been in flux before (there was a pause/rollback of a related billing change earlier in 2026) — worth a quick check of current billing behavior before a large overnight run rather than assuming last month's rules still hold.

**Permission mode**: use `--permission-mode auto`, not `--dangerously-skip-permissions` (`bypassPermissions`). `auto` mode still runs every action through a classifier that blocks anything escalating beyond the stated request, targeting unrecognized infrastructure, or appearing driven by hostile content Claude read — which is a genuinely useful *second* layer on top of the Phase 9.2 prompt-injection framing and the Phase 0 IAM tag-scoping, not a replacement for either. `bypassPermissions` skips that classifier entirely and has no place in a build that's provisioning real AWS infrastructure and security policy. If your account isn't eligible for `auto`, fall back to `--permission-mode acceptEdits` paired with `--allowedTools "Bash(terraform *),Bash(aws *),Read,Edit"` scoped to what each session actually needs.

**Cost cap**: `--max-budget-usd <N>` on every headless invocation — this is the real stopping backstop, since there's no confirmed native iteration-count flag. Wrap the whole invocation in a shell `timeout` as a second, wall-clock backstop:
```
timeout 6h claude -p --permission-mode auto --max-budget-usd 150 \
  --append-system-prompt "$(cat platform-infra/CLAUDE.md)" \
  "/goal <condition — see per-repo sections below>"
```

**Writing the goal condition** (per Claude Code's own guidance, and it matches the discipline this project already needed): name the exact command, name the scope, add an invariant that stops the agent satisfying the letter of the check without the substance, and keep it checkable in as close to one tool call as possible. A vague condition turns `/goal` into an expensive `while true`.

**No native git discipline** — unlike some external orchestrators, `/goal` doesn't automatically create a branch, commit per increment, or roll back a failed step. Say so explicitly in `CLAUDE.md` (below) so it's stated once per repo rather than repeated in every goal.

**`CLAUDE.md` per repo** — loaded automatically at the start of every session, this is where the standing rules live instead of repeating them in each goal condition:
```markdown
# Project constraints — platform-infra

- Work on a branch named `build/<slug>`, never commit directly to `main`.
- Commit after each independently-working increment.
- Every resource created must carry the `Project=dark-factory` tag (and
  `app_name` where applicable), enforced via the AWS provider's default_tags
  block. Never target a resource lacking this tag. Never touch the default VPC.
- Before claiming any verification condition is met, write the actual output
  of the command that proves it to `.claude-verification/<name>.txt`, committed
  alongside the change. A claim with no corresponding file is not trustworthy.
- If you find yourself trying to make a check pass without the underlying goal
  being genuinely true, stop and write a note in `NOTES.md` instead of proceeding.
- On any abort (budget cap, timeout, repeated failure): run `terraform plan`
  against current state and write a summary of what exists vs. what's still
  pending to `NOTES.md` before stopping, so no resource is left ambiguous.
- Security/network/IAM-relevant changes still require human review via
  CODEOWNERS at PR-merge time — this session may prepare and commit them,
  but should not expect or need merge rights to `main`.
```
Equivalent `CLAUDE.md` files go in `platform-governance` and `platform-knowledge`, adjusted for what's actually being built there.

---

## Phase 1 — Platform core (`environments/core/`)

Provision once, shared by all apps:
- VPC, private subnets for compute
- One shared Application Load Balancer, host-based routing (`<app>.yourdomain.com`)
- **ACM certificate** (DNS-validated, via Route53 if the hosted zone doesn't already exist) covering the platform domain and its app subdomains. HTTPS listener on the ALB; HTTP listener exists only to redirect to HTTPS. No plain-HTTP traffic served.
- ECS cluster (Fargate + Fargate Spot capacity providers)
- ECR (one repo per app, created by the app module in Phase 2)
- **Egress control**: a small Fargate task running Squid with a **domain allowlist** (start with `github.com`, `api.anthropic.com`; nothing else by default), placed in a **public subnet with its own public IP** rather than behind a separate NAT Gateway — this is the platform's only egress path and doubles as the NAT replacement, saving the NAT Gateway's base cost. All other agent tasks stay in private subnets with no route to the internet except through this proxy. A denied domain fires a CloudWatch event that starts the escalation chain (Phase 3) rather than failing silently. See Phase 10 for making this proxy itself resilient — it's the platform's one genuine single point of failure.
- Gateway VPC endpoints for S3 and DynamoDB (free). Hold off on paid interface endpoints (ECR, CloudWatch Logs, CodeArtifact) until Cost Explorer shows NAT/proxy data-processing charges to those specific services exceeding the ~$22–36/month fixed cost of adding them.
- **AWS CodeArtifact**: one domain (`platform`), with `npm-store` and `pypi-store` repos upstream to npmjs/PyPI. Per-app repos (created in Phase 2) point upstream to these. CI/CD auth via `aws codeartifact get-authorization-token`, IAM-scoped per repo.
- SSM Parameter Store (not Secrets Manager) for shared config/secrets.
- Governor DynamoDB table (`governor`), on-demand: `governor_id (app_id + window), window_start, window_end, tokens_used, monthly_budget_remaining, monthly_resets_at`.
- Parked-tasks DynamoDB table (`parked_tasks`), on-demand: `task_id, app_id, payload, severity, state_hash, parked_at, resume_after`.

Outputs published via SSM Parameter Store (not raw remote state): ALB ARN/listener ARN, ECS cluster ID/ARN, VPC ID, private subnet IDs, proxy security group ID, CodeArtifact repo endpoints.

## Phase 2 — Reusable app module (`modules/app-blue-green/`)

Inputs: `app_name` (string), `container_image` (string), `severity_tags` (map for CloudWatch alarms), `canary_config` (object):
```hcl
variable "canary_config" {
  type = object({
    weight_percent = number   # e.g. 10
    bake_minutes   = number   # e.g. 5, or 10-15 for payment/auth/data-write paths
    error_rate_threshold_pct = number
    p99_latency_threshold_ms = number
    alarm_evaluation_periods = number  # default 3
    alarm_datapoints_to_alarm = number # default 2 (the "2-of-3" pattern)
  })
}
```

Provisions per app:
- ECR repo, ECS service, task definition — tagged `app_name = var.app_name` on the task role, execution role, and every resource created, in addition to `Project=dark-factory`. This tag is what Phase 9.9's ABAC isolation policies key off — without it, per-app IAM scoping has nothing to condition on.
- Blue and green target groups.
- CodeDeploy application configured for ECS blue/green, with CloudWatch-alarm-gated bake — use CodeDeploy's native rollback, don't build custom rollback logic.
- Two ALB listener rules, host-matched to this app: (1) high-priority, matches `X-Force-Target` header **plus** a valid `X-Internal-Auth` token (see 9.1) → routes directly to that target group; (2) default, weighted forward per the current canary percentage.
- CloudWatch log group (7–14 day retention) with a subscription filter on ERROR/Exception patterns feeding Phase 5.
- Bake defaults: 5 minutes at 10% canary weight, 2-of-3 breaching 1-minute alarm periods, standard paths; 10–15 minutes for payment/auth/data-write paths.
- Fast-switch sequencing: build/push image and warm the green tasks *before* the visible deploy moment; the deploy itself is the ALB weight update (seconds); bake/rollback continues async. The landing-page timestamp (Phase 8) reflects bake-confirmed deploys, not the push moment.

Onboarding a new app = add `environments/apps/<name>/main.tf` calling this module + `terraform apply`.

## Phase 3 — Escalation chain of command

**Chain**: App agent (worker) → Platform agent (Opus-tier, "senior") → Human. No skipping tiers.
- **GitHub Issues** in `platform-governance` is the consultation zone. Labels: `escalation:app`, `escalation:platform`, `needs-human`.
- `CONTRIBUTING.md` defines the escalation issue schema: what's needed, why, what was tried, severity, links.
- **SQS escalation queue**: worker agent posts when stuck; an event-driven dispatcher invokes the platform agent against its own reserved sub-slice of the monthly budget.
- **Slack**: escalations and bypass events post a one-line summary.
- **Bypass rule**: `trigger_source: customer_reported` AND `severity: P1_outage` bypasses the token governor (can go negative). Tagged at ingestion, no LLM call needed to classify.
- **Absolute rule**: security posture changes always escalate to `needs-human` — the platform agent may add a risk assessment but never auto-approves this category.

## Phase 4 — Token governor

**Two pools, don't conflate them**: interactive Claude Code (5-hour/weekly, humans typing or supervising a session) vs. the programmatic pool (headless/unattended). The dark factory's *runtime* automated loop draws from the programmatic pool — same category as the build sessions described in Execution model above.

1. Every headless agent task calls a governor Lambda ("may I spend ~N tokens") before hitting the Anthropic API.
2. Rolling-window model: if `now >= window_end`, start a fresh window (`window_start = now`, `window_end = now + 5h`, `tokens_used = 0`).
3. Reserve via DynamoDB `UpdateItem` with a condition expression (`tokens_used + estimate <= window_budget`) — safe under concurrent tasks.
4. Per-window budget computed dynamically: `per_window_budget = monthly_budget_remaining / 5hr_windows_remaining_until_monthly_reset`.
5. Reconcile against actual `usage.input_tokens`/`output_tokens` after the real call.
6. Reserve a fixed slice for platform-agent (Opus) escalation calls, separate from routine app-agent spend.
7. **Per-app fairness floor**: reserve a minimum guaranteed token floor per active app per window; the dynamic-surplus formula allocates everything above that floor — prevents one noisy app starving others.

**Park/resume — sub-dollar, no polling**:
1. Rejected non-bypass task writes payload + a state fingerprint (`hash(alarm state + git HEAD SHA of affected paths + last N log signature lines)`) to `parked_tasks`, exits — zero cost while parked.
2. One-time EventBridge Scheduler rule targeting `window_end` invokes a resume-dispatcher Lambda.
3. Dispatcher re-checks budget; resume or reschedule (capped backoff).
4. Before resuming, recompute the fingerprint: match → resume; alarm clear → close out, zero tokens spent; SHA changed but alarm still firing → cheap re-triage first.
5. Multiple parked tasks drain in priority order up to what the fresh window allows.

## Phase 5 — Log-triggered agent kickoff

CloudWatch Logs subscription filter → Lambda → EventBridge → Step Functions:
1. Classify trigger (`trigger_source`, `severity`) — cheap rule evaluation.
2. Governor check. Proceed / queue-and-park / bypass.
3. **Prompt-injection framing**: log content is wrapped as explicitly untrusted data, never instructions. A cheap Haiku classification step ("does this contain embedded instructions?") runs before the content reaches the fix agent; strip/flag before proceeding.
4. Proceed: Fargate Spot task running `claude -p` with the error context, repo access, fix-and-PR instruction.
5. On completion: PR opens, CI runs (Phase 7), merge triggers deploy (Phase 2).
6. On stuck/ambiguous: escalate per Phase 3.

## Phase 6 — Shared knowledge repo (`platform-knowledge/`)

```
inbox/            # raw signal, write-only for agents — never read in routine queries
candidates/         # proposed generalization, not yet cross-app-proven
patterns/            # promoted, cross-app evidence, trusted
anti-patterns/        # promoted failure modes — human-gated promotion only
experiments/            # hypothesis → method (often a canary-header-routed test) → result
open-questions/           # flagged, unresolved, no test run yet
archive/                    # decayed/superseded, excluded from default scope
SUMMARY.md                    # auto-generated digest — top patterns + "recently active"
CONTRIBUTING.md                 # schema contract
```
Frontmatter: `status`, `confidence`, `times_cited`, `occurred_at`, `last_reinforced_at`, `evidence`.

**Event-driven, near-instant**: every closed escalation/resolved experiment writes an `inbox/` stub the moment it closes. That commit fires a per-item Haiku distillation pass (Semble `find_related()` clusters it against existing candidates) within seconds, writing to `candidates/`/`open-questions/` via PR. Citation counts bump immediately; promotion to `patterns/` triggers automatically once an entry is cited by **more than one app** (cross-app requirement). Promotion to `anti-patterns/` is always human-gated. Decay runs as a daily sweep, moving uncited `patterns/` entries to `archive/` — nothing deleted, just out of default scope.

**Read/write boundary**: each app's Semble MCP instance indexes only `patterns/`, `anti-patterns/`, `experiments/`, `open-questions/` — `inbox/` and `archive/` are never in routine scope. `SUMMARY.md` is injected directly into every app factory's system context; Semble search handles the long tail. `.mcp.json` wires Semble in and is verified with a real query, not just file existence.

**PII scan**: regex + Haiku classification pass between `inbox/` and `candidates/` — redact/reject before anything platform-wide-visible is written.

## Phase 7 — CI/CD parity + fast attestation

- One `Makefile` per repo (`make check` = lint + typecheck + test + build), called by both a pre-push hook and GitHub Actions — cannot drift.
- **Attestation cache**: pre-push hook, on success, uploads a content-hash marker to S3. CI checks for that hash first: match → fast-path (still runs a secrets scan); no match → full run, cache on pass.
- CodeArtifact as the npm/PyPI proxy for all installs. First-time pull of a previously-unseen package → low-tier automatic escalation.

## Phase 8 — Landing page footnote

Last step of a bake-confirmed deploy writes `{"app", "sha", "deployed_at"}` to S3. Landing page fetches once via CloudFront, computes "X minutes ago" client-side.

---

## Phase 9 — Security hardening

**9.1 — Canary force-header authentication (lives in `platform-infra` for the KMS key/Lambda; WAF ACL in `platform-governance`)**
WAF Web ACL on the shared ALB: AWS Managed Core Rule Set + rate-based rule + a custom rule requiring `X-Force-Target` to be accompanied by a valid `X-Internal-Auth` value. Replace a naive shared secret with an **IAM-anchored short-lived token**: a small internal Lambda (IAM-authenticated) that only agent task roles can invoke, minting a ~60-second KMS-signed token. Ties trust to IAM identity instead of a rotated static secret; every mint is CloudTrail-logged. Do not use AWS Private CA/mTLS here (~$50–400/mo) — disproportionate to the problem.

**9.2 — Prompt injection** — see Phase 5.3 above; same fix, filed here for the security review record.

**9.3 — Terraform-apply identity** — GitHub Actions OIDC federation → scoped IAM role assumption per apply. No static AWS keys in GitHub secrets.

**9.4 — Enforce human-gating on security changes** — CODEOWNERS on `**/iam/**`, `**/network/**`, `**/security/**`; `checkov`/`tfsec` as a required CI check hard-blocking IAM-widening or `0.0.0.0/0` security-group changes regardless of PR author.

**9.5 — PII scanning** — see Phase 6.

**9.6 — Scoped git write access** — a GitHub App installed per-repo, minimal scopes, created by hand in Phase 0.

**9.7 — Governor fairness floor** — see Phase 4.

**9.8 — Monitor the automation layer itself** — CloudWatch alarms on distillation Lambda error rate, `parked_tasks` table size, governor Lambda throttle rate. One AWS Budgets alert with an action (pause EventBridge rules) as a dollar-based circuit breaker — first two action-enabled budgets are free.

**9.9 — Per-app AWS isolation via ABAC (lives in `platform-infra`, extends Phase 2's module)**
One policy template per resource type, scoped automatically via `${aws:PrincipalTag/app_name}` — new apps get isolation without hand-writing new policies. Applies to: ECS service/task-def actions, S3 Terraform state (path-scoped to `apps/<app_name>/*`), the governor DynamoDB table (`dynamodb:LeadingKeys` scoped to `app_name`), SSM parameters (`/apps/<app_name>/*`), and `iam:PassRole` (cannot hand off to another app's role). ECR and CloudWatch log groups follow the same `aws:ResourceTag/app_name` pattern. **Platform resources are never write-accessible to any app role** — apps get read-only access to published `/platform/*` SSM outputs only. **Network isolation is independent of IAM**: each app gets its own security group permitting traffic only to/from the shared ALB and the egress proxy — default-deny means no cross-app network path exists regardless of what IAM says.

**9.10 — Cross-app suggestion identity (lives in `platform-governance`, extends 9.6)**
A second GitHub App, installed org-wide, with `issues:write` everywhere but `contents:write` only on repos it owns. An app agent uses it to open an issue on a peer app's repo, or fork it and open a PR — GitHub's fork/PR model means it never needs write access to the target repo. The peer's own CODEOWNERS governs whether it merges.

## Phase 10 — Platform-layer failover (the one genuine platform SPOF)

Most platform components (DynamoDB, Lambda, Step Functions, the ECS control plane, ALB, WAF, CodeArtifact) are AWS-managed and already multi-AZ by default — there's nothing to blue/green there, and duplicating them would be pure added cost with no real benefit. The one place cost optimization deliberately created a single point of failure is **the merged NAT+proxy task from Phase 1**: one instance, one AZ, and every app's agent egress depends on it.

- Run the proxy as an ECS service with two tasks (blue + green) across two AZs. Agent tasks reference it by a private DNS name via `HTTP_PROXY`, not a raw IP.
- Route53 private hosted zone with a **CloudWatch-alarm-backed health check** on blue's task health (private resources can't be probed directly), Failover routing policy — automatically resolves to green when blue's alarm trips.
- The same alarm writes a flag to SSM Parameter Store; `platform-infra`'s CI pipeline checks that flag before allowing `terraform apply` to proceed — fails fast with a clear message if the platform is in a failed-over state, so nothing changes about the degraded component until blue recovers. Reuses the CI-gate pattern from 9.4.
- **Cost**: ~$8–10/mo for the second proxy task, ~$0.50/mo hosted zone, health check free (first 50 AWS-endpoint checks/account are free). Total ~$9–11/mo.
- **Explicitly out of scope here**: true region-level DR (duplicating the VPC/ALB/ECS/DynamoDB Global Tables in a second AWS region). That's a legitimately larger, separate project — roughly doubles most fixed platform costs plus cross-region replication charges — not something to fold into this build casually.

---

## Suggested build sessions — Claude Code native

Complete Phase 0 by hand first. Write each repo's `CLAUDE.md` (per Execution model above) before starting its session. One session per repo, `platform-infra` before `platform-governance`'s items that reference its resources (WAF ACL, OIDC role).

**`platform-infra` — Phases 1, 2, 4, 5, 8, 9.1, 9.9, 10:**
```bash
cd platform-infra
timeout 8h claude -p --permission-mode auto --max-budget-usd 200 \
  --append-system-prompt "$(cat CLAUDE.md)" \
  "/goal terraform plan shows no errors and terraform apply succeeds against \
the scratch AWS account for environments/core, two test apps under \
environments/apps (a second app is required to prove isolation, not just \
build one), the landing-page footnote resources, and the Phase 10 dual-proxy \
failover; every created resource carries the Project=dark-factory tag and \
every app-scoped resource additionally carries app_name, confirmed via \
'aws resourcegroupstaggingapi get-resources' — not assumed; the ALB serves \
only HTTPS with a valid ACM cert and redirects HTTP to HTTPS, confirmed via \
a real curl against both listeners; the governor Lambda is proven to enforce \
its window budget by invoking it twice back-to-back and confirming the \
second call is rejected once the test budget is exhausted; a test execution \
of the Phase 5 Step Functions state machine reaches the governor-check state \
successfully; the Phase 9.9 ABAC policies are proven — not just written — by \
assuming test-app-1's task role and confirming a real API call against \
test-app-2's tagged ECS service, DynamoDB partition, and SSM path is denied; \
the Phase 10 Route53 failover is proven by stopping blue's task and \
confirming DNS resolves to green within the health check's failure \
threshold, then confirming a subsequent terraform apply is blocked by the CI \
gate while in that failed-over state"
```
Verify the run's `.claude-verification/` files afterward — that's what to actually inspect, not the prose Claude reports at the end.

**`platform-governance` — Phases 3, 9.2–9.8, 9.10:**
```bash
cd platform-governance
timeout 5h claude -p --permission-mode auto --max-budget-usd 100 \
  --append-system-prompt "$(cat CLAUDE.md)" \
  "/goal CONTRIBUTING.md defines the escalation issue schema; CODEOWNERS \
restricts iam/network/security paths; checkov/tfsec runs as a required CI \
check that fails on IAM-widening or 0.0.0.0/0 security group changes, \
verified by opening a deliberately-bad test PR against this repo's own CI, \
confirming the check blocks it, then closing it without merging; the WAF Web \
ACL exists on the ALB, referencing the platform-infra KMS key/Lambda ARNs \
read from SSM, with the X-Force-Target and rate-based rules active; the \
GitHub OIDC provider and scoped IAM role are confirmed via aws cli, not \
asserted; the Phase 9.10 cross-app suggestion GitHub App is proven by using \
it to open a real issue on a second test app repo and fork-and-PR a trivial \
change, confirming it never held write access to that repo's default branch"
```

**`platform-knowledge` — Phase 6:**
```bash
cd platform-knowledge
timeout 3h claude -p --permission-mode auto --max-budget-usd 60 \
  --append-system-prompt "$(cat CLAUDE.md)" \
  "/goal the inbox/candidates/patterns/anti-patterns/experiments/ \
open-questions/archive structure exists with CONTRIBUTING.md defining the \
frontmatter schema; .mcp.json wires Semble for search over this repo, \
confirmed by a real query returning a result, not just the config file \
existing; the event-driven distillation Lambda source is written and \
unit-tested; a sample inbox entry successfully produces a candidate/ file \
when the Lambda is invoked locally against it"
```

Review each branch before merging — nothing here substitutes for your review of the first real infra build. Treat every run as producing a reviewable PR, not a live deploy.

## Open questions flagged for human decision
- Whether "deployed" in any user-facing UI means the fast-switch moment or the bake-confirmed moment.
- Initial NAT/proxy domain allowlist beyond `github.com`/`api.anthropic.com` — anything else should escalate through Phase 3.
- Citation-count threshold for auto-promotion to `patterns/` (default of 2 cross-app citations is a starting point, untested at real volume).
- Confirm current headless/programmatic billing behavior before a large run — this has changed at least once already in 2026.
- Confirm `auto` permission-mode eligibility on the account being used before the first session.