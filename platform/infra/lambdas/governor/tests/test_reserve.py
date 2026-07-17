from datetime import datetime, timedelta, timezone

import pytest

from reserve import (
    WINDOW_LENGTH,
    compute_per_window_budget,
    evaluate_reservation,
    new_window_state,
    reconcile,
    start_new_window_if_expired,
)

NOW = datetime(2026, 7, 17, 12, 0, tzinfo=timezone.utc)


def make_state(**overrides):
    base = new_window_state(
        app_id="widget-tracker",
        now=NOW,
        monthly_budget_remaining=1_000_000,
        monthly_resets_at=NOW + timedelta(days=30),
    )
    return base.__class__(**{**base.__dict__, **overrides})


def test_window_does_not_roll_before_expiry():
    state = make_state()
    rolled = start_new_window_if_expired(state, NOW + timedelta(hours=1))
    assert rolled.window_start == state.window_start
    assert rolled.tokens_used == state.tokens_used


def test_window_rolls_after_expiry_and_resets_tokens_used():
    state = make_state(tokens_used=500)
    later = NOW + WINDOW_LENGTH + timedelta(minutes=1)
    rolled = start_new_window_if_expired(state, later)
    assert rolled.window_start == later
    assert rolled.window_end == later + WINDOW_LENGTH
    assert rolled.tokens_used == 0


def test_per_window_budget_divides_by_windows_remaining():
    # 30 days remaining / 5h windows = 144 windows
    state = make_state(monthly_budget_remaining=1_440_000)
    budget = compute_per_window_budget(state, NOW)
    assert budget == 10_000


def test_per_window_budget_floors_at_one_window_near_reset():
    state = make_state(
        monthly_budget_remaining=5_000,
        monthly_resets_at=NOW + timedelta(minutes=1),
    )
    budget = compute_per_window_budget(state, NOW)
    assert budget == 5_000  # 1 window's worth, not divided further


def test_per_window_budget_never_negative_or_divides_by_zero():
    state = make_state(monthly_budget_remaining=0)
    assert compute_per_window_budget(state, NOW) == 0


def test_reservation_allowed_within_budget():
    state = make_state(monthly_budget_remaining=1_440_000)  # 10k/window
    result = evaluate_reservation(state, estimate=3_000, now=NOW)
    assert result.allowed is True
    assert result.new_state.tokens_used == 3_000


def test_reservation_rejected_when_it_would_exceed_budget():
    state = make_state(monthly_budget_remaining=1_440_000, tokens_used=9_000)
    result = evaluate_reservation(state, estimate=3_000, now=NOW)
    assert result.allowed is False
    assert result.new_state.tokens_used == 9_000  # unchanged on rejection
    assert "exceed" in result.reason


def test_reservation_after_window_roll_starts_from_zero():
    state = make_state(monthly_budget_remaining=1_440_000, tokens_used=9_999)
    later = NOW + WINDOW_LENGTH + timedelta(minutes=1)
    result = evaluate_reservation(state, estimate=3_000, now=later)
    assert result.allowed is True
    assert result.new_state.tokens_used == 3_000
    assert result.new_state.window_start == later


def test_back_to_back_calls_second_rejected_once_budget_exhausted():
    """Mirrors the platform-infra build doc's own verification condition:
    'invoking it twice back-to-back and confirming the second call is
    rejected once the test budget is exhausted.'
    """
    state = make_state(
        monthly_budget_remaining=5_000,
        monthly_resets_at=NOW + timedelta(hours=1),  # within one window
        tokens_used=0,
    )
    first = evaluate_reservation(state, estimate=4_000, now=NOW)
    assert first.allowed is True

    second = evaluate_reservation(first.new_state, estimate=4_000, now=NOW)
    assert second.allowed is False


def test_reconcile_true_ups_tokens_used_and_monthly_remaining():
    state = make_state(monthly_budget_remaining=10_000, tokens_used=3_000)
    reconciled = reconcile(state, reserved_estimate=3_000, actual_tokens=3_500)
    assert reconciled.tokens_used == 3_500
    assert reconciled.monthly_budget_remaining == 10_000 - 3_500


def test_reconcile_handles_overestimate_without_going_negative():
    state = make_state(monthly_budget_remaining=10_000, tokens_used=3_000)
    reconciled = reconcile(state, reserved_estimate=3_000, actual_tokens=1_000)
    assert reconciled.tokens_used == 1_000
    assert reconciled.monthly_budget_remaining == 10_000 - 1_000

    # tokens_used can't be driven negative even with a wild overestimate
    reconciled2 = reconcile(state, reserved_estimate=3_000, actual_tokens=0)
    assert reconciled2.tokens_used == 0
