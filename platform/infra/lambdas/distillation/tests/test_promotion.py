from promotion import (
    CROSS_APP_CITATION_THRESHOLD,
    decide_anti_pattern_promotion,
    decide_candidate_promotion,
)


def test_single_app_citation_stays_in_candidates():
    decision = decide_candidate_promotion(frozenset({"widget-tracker"}))
    assert decision.action == "stay_in_candidates"


def test_two_distinct_apps_promotes_to_patterns():
    decision = decide_candidate_promotion(frozenset({"widget-tracker", "invoice-bot"}))
    assert decision.action == "promote_to_patterns"


def test_same_app_citing_repeatedly_does_not_promote():
    # frozenset of app IDs already collapses repeats — this test documents
    # that the caller must pass distinct app IDs, not a citation count.
    decision = decide_candidate_promotion(frozenset({"widget-tracker"}))
    assert decision.action == "stay_in_candidates"
    assert "1 distinct app" in decision.reason


def test_threshold_is_the_documented_default():
    assert CROSS_APP_CITATION_THRESHOLD == 2


def test_anti_pattern_promotion_always_requires_human():
    decision = decide_anti_pattern_promotion()
    assert decision.action == "requires_human"
