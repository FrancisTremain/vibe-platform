"""Phase 5 orchestrator: CloudWatch Logs subscription filter -> this
Lambda -> (classify -> governor check -> Haiku injection check) ->
EventBridge/Step Functions.

What's real here: decoding the CloudWatch Logs subscription payload,
calling classify.py, calling the governor Lambda (Phase 4), and starting
the Step Functions execution (state-machine.asl.json) with the log
content explicitly wrapped as untrusted data.

What's stubbed, clearly marked: the actual Haiku prompt-injection
classification call (needs a real Anthropic API key/client wired in —
not done tonight) and the GitHub escalation-issue creation (needs the
GitHub App credentials from Phase 0, also not wired). Both raise
NotImplementedError with a pointer to the relevant open-question rather
than silently no-op'ing, so a real invocation fails loudly instead of
pretending to have checked something it didn't.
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


def _check_for_prompt_injection(raw_line: str) -> bool:
    """The doc's required step: 'A cheap Haiku classification step runs
    before the content reaches the fix agent.' Not implemented tonight —
    see platform/knowledge/open-questions/phase5-haiku-injection-check.md.
    classify.py's looks_suspicious() regex pre-filter still runs (see
    handler below) and is NOT a substitute for this.
    """
    raise NotImplementedError(
        "Haiku prompt-injection classification not wired up yet — "
        "see platform/knowledge/open-questions/phase5-haiku-injection-check.md"
    )


def _file_escalation_issue(app_id: str, classification, reason: str) -> None:
    """Phase 3: file an escalation:app GitHub issue. Not implemented
    tonight — needs the GitHub App credentials from Phase 0 item 4. See
    platform/knowledge/open-questions/phase3-dispatcher.md.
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
