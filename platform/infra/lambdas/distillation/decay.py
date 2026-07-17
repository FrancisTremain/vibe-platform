"""Phase 6 — the daily decay sweep: uncited patterns/ entries move to
archive/ (nothing deleted, just out of default scope). Pure, no AWS calls
— handler.py (not built yet) would list the actual files and call this
per-entry.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta

DEFAULT_DECAY_AFTER = timedelta(days=90)  # doc doesn't specify a number — see
# platform/knowledge/assumptions/2026-07-17-misc-infra-defaults.md


@dataclass(frozen=True)
class DecayDecision:
    action: str  # "archive" | "keep"
    reason: str


def decide_decay(
    last_reinforced_at: datetime,
    now: datetime,
    decay_after: timedelta = DEFAULT_DECAY_AFTER,
) -> DecayDecision:
    age = now - last_reinforced_at
    if age > decay_after:
        return DecayDecision(
            action="archive",
            reason=f"uncited for {age.days} days (> {decay_after.days}-day threshold)",
        )
    return DecayDecision(action="keep", reason=f"last reinforced {age.days} days ago")
