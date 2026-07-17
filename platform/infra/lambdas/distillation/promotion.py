"""Phase 6 — promotion decisions between candidates/patterns/anti-patterns.
Pure, no AWS/LLM calls. The actual clustering/summarization that produces
a candidate entry from inbox/ signal is a separate, not-yet-built,
Haiku-backed step — see
platform/knowledge/open-questions/phase6-distillation-lambda.md. This
module only decides what happens to an ENTRY THAT ALREADY EXISTS in
candidates/, given how many distinct apps have cited it.
"""

from __future__ import annotations

from dataclasses import dataclass

CROSS_APP_CITATION_THRESHOLD = 2  # doc's own stated default, untested at real volume


@dataclass(frozen=True)
class PromotionDecision:
    action: str  # "promote_to_patterns" | "stay_in_candidates" | "requires_human"
    reason: str


def decide_candidate_promotion(citing_app_ids: frozenset) -> PromotionDecision:
    """Promotion to patterns/ triggers once cited by more than one app —
    the doc's literal rule, implemented as "count of *distinct apps*
    citing this entry", not "citation count" (a single app citing the
    same entry five times should not promote it — cross-app agreement is
    the signal, not raw popularity).
    """
    distinct_citing_apps = len(citing_app_ids)

    if distinct_citing_apps >= CROSS_APP_CITATION_THRESHOLD:
        return PromotionDecision(
            action="promote_to_patterns",
            reason=(
                f"cited by {distinct_citing_apps} distinct apps "
                f"(>= threshold {CROSS_APP_CITATION_THRESHOLD})"
            ),
        )

    return PromotionDecision(
        action="stay_in_candidates",
        reason=f"cited by only {distinct_citing_apps} distinct app(s)",
    )


def decide_anti_pattern_promotion() -> PromotionDecision:
    """Per the doc: 'Promotion to anti-patterns/ is always human-gated.'
    No conditions, no exceptions — this function exists mainly so calling
    code never has a path that promotes to anti-patterns/ without going
    through this (and getting told no).
    """
    return PromotionDecision(
        action="requires_human",
        reason="anti-pattern promotion is always human-gated, no automatic path exists",
    )
