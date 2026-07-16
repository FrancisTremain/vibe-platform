"""Phase 4 token governor — pure decision logic, no AWS SDK calls.

Kept separate from handler.py so it's unit-testable without mocking
DynamoDB/boto3. The handler wraps this in a DynamoDB conditional
UpdateItem so the actual reservation is atomic under concurrent callers —
these functions only decide *what* the update should be.

Scope note: this module implements steps 1-5 of the doc's Phase 4 (rolling
window, per-window budget, conditional reserve, reconciliation) for a
single app's governor item, which matches the doc's own DynamoDB schema
(governor_id = app_id + window, tokens_used, monthly_budget_remaining,
monthly_resets_at all live on one item — no cross-app state needed for
these steps). Steps 6 (platform-agent reserved slice) and 7 (per-app
fairness floor via dynamic surplus) are cross-app allocation policy that
decides what value monthly_budget_remaining gets *set to* in the first
place — that's a separate periodic allocator job, not built yet. See
platform/knowledge/open-questions/phase4-monthly-allocator.md.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, replace
from datetime import datetime, timedelta, timezone

WINDOW_LENGTH = timedelta(hours=5)


@dataclass(frozen=True)
class GovernorState:
    """Mirrors one item in the `governor` DynamoDB table."""

    app_id: str
    window_start: datetime
    window_end: datetime
    tokens_used: int
    monthly_budget_remaining: int
    monthly_resets_at: datetime

    @property
    def governor_id(self) -> str:
        return f"{self.app_id}#{self.window_start.isoformat()}"


@dataclass(frozen=True)
class ReservationResult:
    allowed: bool
    new_state: GovernorState
    per_window_budget: int
    reason: str


def start_new_window_if_expired(state: GovernorState, now: datetime) -> GovernorState:
    """Step 2: rolling-window model."""
    if now < state.window_end:
        return state
    return replace(
        state,
        window_start=now,
        window_end=now + WINDOW_LENGTH,
        tokens_used=0,
    )


def compute_per_window_budget(state: GovernorState, now: datetime) -> int:
    """Step 4: per_window_budget = monthly_budget_remaining / windows_remaining.

    Floors at 1 window's worth even if monthly_resets_at has already
    passed (the reset itself is a separate concern handled by whatever
    writes monthly_budget_remaining — this function just must never
    divide by zero or go negative).
    """
    seconds_remaining = max(
        (state.monthly_resets_at - now).total_seconds(), WINDOW_LENGTH.total_seconds()
    )
    windows_remaining = max(
        1, math.ceil(seconds_remaining / WINDOW_LENGTH.total_seconds())
    )
    return max(0, state.monthly_budget_remaining) // windows_remaining


def evaluate_reservation(
    state: GovernorState, estimate: int, now: datetime
) -> ReservationResult:
    """Steps 2-3: roll the window if needed, then decide whether `estimate`
    tokens can be reserved against the current window's budget.

    Does not mutate `state` — returns the state the caller should
    conditionally write (via DynamoDB UpdateItem with a condition
    expression on tokens_used, per the doc's "safe under concurrent
    tasks" requirement — the actual conditional write is the handler's
    job, this function only computes what value to attempt writing).
    """
    rolled = start_new_window_if_expired(state, now)
    per_window_budget = compute_per_window_budget(rolled, now)

    if rolled.tokens_used + estimate > per_window_budget:
        return ReservationResult(
            allowed=False,
            new_state=rolled,
            per_window_budget=per_window_budget,
            reason=(
                f"would exceed window budget: {rolled.tokens_used} + {estimate} "
                f"> {per_window_budget}"
            ),
        )

    return ReservationResult(
        allowed=True,
        new_state=replace(rolled, tokens_used=rolled.tokens_used + estimate),
        per_window_budget=per_window_budget,
        reason="reserved",
    )


def reconcile(
    state: GovernorState, reserved_estimate: int, actual_tokens: int
) -> GovernorState:
    """Step 5: after the real API call, true up tokens_used and
    monthly_budget_remaining from the estimate to the actual usage.
    """
    delta = actual_tokens - reserved_estimate
    return replace(
        state,
        tokens_used=max(0, state.tokens_used + delta),
        monthly_budget_remaining=max(0, state.monthly_budget_remaining - actual_tokens),
    )


def new_window_state(
    app_id: str, now: datetime, monthly_budget_remaining: int, monthly_resets_at: datetime
) -> GovernorState:
    return GovernorState(
        app_id=app_id,
        window_start=now,
        window_end=now + WINDOW_LENGTH,
        tokens_used=0,
        monthly_budget_remaining=monthly_budget_remaining,
        monthly_resets_at=monthly_resets_at,
    )
