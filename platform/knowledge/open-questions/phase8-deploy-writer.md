---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/environments/core/landing-page.tf]
---

# Phase 8: nothing writes deploys/&lt;app&gt;.json yet

The landing page (CloudFront + S3, `environments/core/landing-page.tf`)
is built and serves an empty manifest. The doc's design is "last step of
a bake-confirmed deploy writes `{app, sha, deployed_at}` to S3" — that
write itself isn't wired up: it would be a CodeDeploy `AfterAllowTraffic`
lifecycle hook (a small Lambda or script CodeDeploy invokes once traffic
has fully shifted and bake succeeded) that PUTs to
`s3://dark-factory-landing-<account-id>/deploys/<app>.json` and appends
the app name to `deploys/manifest.json` if not already present.

**Not blocking**: the landing page itself works (shows "no apps deployed
yet" honestly rather than something fake). Just incomplete.

**Needs from you**: not really a decision — mostly sequencing, plus one
small judgment call: should the manifest update be a Terraform-managed
list (each app's `environments/apps/<name>/main.tf` adds itself via an
`aws_s3_object` merge, which has the same "shared file across
independent state files" awkwardness as `listener_rule_priority_base`),
or purely runtime (the lifecycle hook Lambda reads-modifies-writes
manifest.json, no Terraform involvement)? I'd lean runtime — cleaner
separation, but flagging since it's a real architectural choice.
