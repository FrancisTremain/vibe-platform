from datetime import datetime, timedelta, timezone

from decay import decide_decay

NOW = datetime(2026, 7, 17, tzinfo=timezone.utc)


def test_recently_reinforced_entry_is_kept():
    decision = decide_decay(last_reinforced_at=NOW - timedelta(days=5), now=NOW)
    assert decision.action == "keep"


def test_entry_past_default_threshold_is_archived():
    decision = decide_decay(last_reinforced_at=NOW - timedelta(days=91), now=NOW)
    assert decision.action == "archive"


def test_entry_exactly_at_threshold_is_kept():
    decision = decide_decay(last_reinforced_at=NOW - timedelta(days=90), now=NOW)
    assert decision.action == "keep"


def test_custom_decay_window_is_respected():
    decision = decide_decay(
        last_reinforced_at=NOW - timedelta(days=10), now=NOW, decay_after=timedelta(days=7)
    )
    assert decision.action == "archive"
