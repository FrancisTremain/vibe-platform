"""Phase 5 orchestrator: CloudWatch Logs subscription filter -> this
Lambda -> classify -> governor check -> Step Functions.

Design decision (2026-07-17, superseding an earlier draft of this
comment): this is a "check and merge if it looks good, escalate only
sometimes" factory, not a "human reviews every fix" one. There is
deliberately NO per-event LLM classification call (no Haiku
prompt-injection check) — that idea is rejected, not just deferred. The
layered defense instead is: the free regex pre-filter (classify.py's
looks_suspicious), required CI checks (tests/build/lint + tfsec/checkov)
that a bad diff can't pass regardless of who wrote it, CODEOWNERS forcing
human review on IAM/network/security paths no matter how confident the
agent is, and the network/IAM isolation already built limiting blast
radius. See platform/knowledge/open-questions/phase5-haiku-injection-check.md
for the full reasoning and
platform/knowledge/open-questions/phase5-branch-protection.md for the one
real gap this surfaces (none of the above is enforced at the GitHub
level yet without a branch protection rule).

What's stubbed, clearly marked: GitHub escalation-issue creation on the
FAILURE path (needs the GitHub App credentials from Phase 0, not wired
yet) — raises NotImplementedError with a pointer to the relevant
open-question rather than silently no-op'ing.
"""

from __future__ import annotations

import base64
import gzip
import json
import os

import boto3

from classify import classify_event

GOVERNOR_LAMBDA_NAME = os.environ.get("GOVERNOR_LAMBDA_NAME", "dark-factory-governor-reserve")
STATE_MACHINE_ARN = os.environ.get("STATE_MACHINE_ARN")
TOKEN_ESTIMATE_PER_FIX_ATTEMPT = int(os.environ.get("TOKEN_ESTIMATE_PER_FIX_ATTEMPT", "50000"))

_lambda_client = boto3.client("lambda")
_sfn_client = boto3.client("stepfunctions")


def _decode_subscription_event(event: dict) -> list[str]:
    """CloudWatch Logs subscription filter events arrive as a
    base64-encoded, gzip-compressed JSON blob (AWS's standard format, not
    specific to this project)."""
    compressed = base64.b64decode(event["awslogs"]["data"])
    payload = json.loads(gzip.decompress(compressed))
    return [e["message"] for e in payload.get("logEvents", [])]


def _file_escalation_issue(app_id: str, classification, reason: str) -> None:
    """Phase 3: file an escalation:app GitHub issue — the FAILURE-path
    escalation only (state machine EscalateForInjectionReview /
    EscalateForTaskFailure), not something that runs on every event. Not
    yet wired to those Step Functions failure states (would be an
    EventBridge rule on execution-failed -> this), and not implemented
    tonight regardless — needs the GitHub App credentials from Phase 0
    item 4. See platform/knowledge/open-questions/phase3-dispatcher.md.
    """
    raise NotImplementedError(
        "GitHub escalation issue creation not wired up yet — "
        "see platform/knowledge/open-questions/phase3-dispatcher.md"
    )


def handler(event: dict, _context=None) -> dict:
    app_id = event.get("app_id") or os.environ.get("APP_ID", "unknown")
    results = []

    for raw_line in _decode_subscription_event(event):
        classification = classify_event(raw_line)

        if classification.bypasses_governor:
            action = "proceed_bypass"
        else:
            reservation = _lambda_client.invoke(
                FunctionName=GOVERNOR_LAMBDA_NAME,
                InvocationType="RequestResponse",
                Payload=json.dumps(
                    {"app_id": app_id, "estimate": TOKEN_ESTIMATE_PER_FIX_ATTEMPT}
                ).encode("utf-8"),
            )
            decision = json.loads(reservation["Payload"].read())
            action = "proceed" if decision.get("allowed") else "park"

        if action in ("proceed", "proceed_bypass"):
            _sfn_client.start_execution(
                stateMachineArn=STATE_MACHINE_ARN,
                input=json.dumps(
                    {
                        "app_id": app_id,
                        "severity": classification.severity,
                        "trigger_source": classification.trigger_source,
                        # Explicitly framed as untrusted data for
                        # everything downstream, per Phase 5.3 / 9.2 —
                        # never treated as instructions.
                        "untrusted_log_content": raw_line,
                        "looks_suspicious_prefilter": classification.looks_suspicious,
                    }
                ),
            )

        results.append({"reason": classification.reason, "action": action})

    return {"processed": len(results), "results": results}
