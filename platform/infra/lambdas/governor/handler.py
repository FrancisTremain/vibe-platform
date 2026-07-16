"""Governor Lambda entry point. Thin wrapper around reserve.py: does the
DynamoDB read/conditional-write, delegates all decision logic to the pure
functions in reserve.py (which is what tests/test_reserve.py exercises
directly, without needing boto3 or a real table).

Not unit tested here (would need moto/a real DynamoDB) — see
platform/knowledge/open-questions/phase4-monthly-allocator.md for what's
still missing around this (the monthly allocator that sets
monthly_budget_remaining in the first place).
"""

from __future__ import annotations

import os
from datetime import datetime, timezone

import boto3
from botocore.exceptions import ClientError

from reserve import GovernorState, evaluate_reservation, new_window_state, reconcile

TABLE_NAME = os.environ.get("GOVERNOR_TABLE_NAME", "dark-factory-governor")
_dynamodb = boto3.resource("dynamodb")


def _table():
    return _dynamodb.Table(TABLE_NAME)


def _load_state(app_id: str, now: datetime) -> GovernorState:
    # DynamoDB can't do begins_with on a hash key — query the by-app GSI
    # (hash_key=app_id, range_key=window_start) instead, sorted descending
    # to get the latest window in one read. See dynamodb.tf's comment on
    # the aws_dynamodb_table.governor GSI for why this index exists.
    resp = _table().query(
        IndexName="by-app",
        KeyConditionExpression=boto3.dynamodb.conditions.Key("app_id").eq(app_id),
        ScanIndexForward=False,
        Limit=1,
    )
    items = resp.get("Items", [])
    if not items:
        # No prior item at all — caller must supply the initial monthly
        # allocation; the monthly allocator (not yet built) is what would
        # normally have seeded this. Fail closed rather than invent a
        # budget.
        raise LookupError(
            f"no governor item found for app_id={app_id!r} — monthly budget "
            "must be seeded before first reservation"
        )
    item = items[0]
    return GovernorState(
        app_id=app_id,
        window_start=datetime.fromisoformat(item["window_start"]),
        window_end=datetime.fromisoformat(item["window_end"]),
        tokens_used=int(item["tokens_used"]),
        monthly_budget_remaining=int(item["monthly_budget_remaining"]),
        monthly_resets_at=datetime.fromisoformat(item["monthly_resets_at"]),
    )


def _put_state(state: GovernorState, expected_tokens_used: int | None) -> bool:
    """Conditional write — the doc's 'safe under concurrent tasks'
    requirement. Returns False (not True) if the condition failed, i.e.
    another concurrent call already changed tokens_used since we read it.
    """
    item = {
        "governor_id": state.governor_id,
        "app_id": state.app_id,
        "window_start": state.window_start.isoformat(),
        "window_end": state.window_end.isoformat(),
        "tokens_used": state.tokens_used,
        "monthly_budget_remaining": state.monthly_budget_remaining,
        "monthly_resets_at": state.monthly_resets_at.isoformat(),
    }
    try:
        if expected_tokens_used is None:
            _table().put_item(Item=item)
        else:
            _table().put_item(
                Item=item,
                ConditionExpression="tokens_used = :expected",
                ExpressionAttributeValues={":expected": expected_tokens_used},
            )
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise


def reserve(event: dict, _context=None) -> dict:
    """event: {"app_id": str, "estimate": int}"""
    app_id = event["app_id"]
    estimate = int(event["estimate"])
    now = datetime.now(timezone.utc)

    for _attempt in range(3):  # small retry budget for concurrent-write races
        state = _load_state(app_id, now)
        result = evaluate_reservation(state, estimate, now)

        if not result.allowed:
            return {
                "allowed": False,
                "reason": result.reason,
                "per_window_budget": result.per_window_budget,
            }

        if _put_state(result.new_state, expected_tokens_used=state.tokens_used):
            return {
                "allowed": True,
                "per_window_budget": result.per_window_budget,
                "tokens_used": result.new_state.tokens_used,
            }
        # condition failed -> another caller raced us, retry with fresh read

    return {"allowed": False, "reason": "too much concurrent contention, retries exhausted"}


def reconcile_usage(event: dict, _context=None) -> dict:
    """event: {"app_id": str, "reserved_estimate": int, "actual_tokens": int}"""
    app_id = event["app_id"]
    now = datetime.now(timezone.utc)
    state = _load_state(app_id, now)
    reconciled = reconcile(state, event["reserved_estimate"], event["actual_tokens"])
    _put_state(reconciled, expected_tokens_used=None)
    return {
        "tokens_used": reconciled.tokens_used,
        "monthly_budget_remaining": reconciled.monthly_budget_remaining,
    }
