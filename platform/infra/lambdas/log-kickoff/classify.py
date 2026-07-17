"""Phase 5 step 1 — cheap, pure classification of a single log event, no
AWS/LLM calls. handler.py wraps this with the actual governor check
(Phase 4). `looks_suspicious` (regex pre-filter) is the FINAL
prompt-injection gate by design, not a stand-in for a Haiku call — see
platform/knowledge/open-questions/phase5-haiku-injection-check.md for why
a per-event LLM classification call was rejected in favor of this plus
required CI checks, CODEOWNERS, and network/IAM isolation.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass

SEVERITIES = ("P1_outage", "P2_degraded", "P3_non_urgent")

_CRITICAL_PATTERN = re.compile(r"\b(CRITICAL|FATAL|P1)\b", re.IGNORECASE)
_ERROR_PATTERN = re.compile(r"\b(ERROR|Exception|Traceback)\b")

# Deliberately the ONLY prompt-injection check (no Haiku call backs this
# up) — a false negative here proceeds to the fix agent relying on CI
# checks/CODEOWNERS/network isolation instead; a false positive just
# means an unnecessary escalation. See
# platform/knowledge/open-questions/phase5-haiku-injection-check.md for
# why this tradeoff was made deliberately.
_SUSPICIOUS_PATTERNS = [
    re.compile(p, re.IGNORECASE)
    for p in [
        r"ignore (all|any|the )?(previous|prior|above) instructions",
        r"you are now",
        r"system prompt",
        r"\bact as\b",
        r"disregard (all|any|the )?(previous|prior|above)",
        r"\bassistant:\s",
        r"\bsystem:\s",
    ]
]


@dataclass(frozen=True)
class Classification:
    severity: str
    trigger_source: str
    bypasses_governor: bool
    looks_suspicious: bool
    reason: str


def _extract_structured_fields(raw_line: str) -> dict:
    """App log lines may be plain text or JSON. Best-effort JSON parse;
    falls back to an empty dict for plain text (still classified via
    pattern matching on the raw string)."""
    try:
        parsed = json.loads(raw_line)
        return parsed if isinstance(parsed, dict) else {}
    except (json.JSONDecodeError, TypeError):
        return {}


def classify_severity(raw_line: str, fields: dict) -> str:
    explicit = fields.get("severity")
    if explicit in SEVERITIES:
        return explicit
    if _CRITICAL_PATTERN.search(raw_line):
        return "P1_outage"
    if _ERROR_PATTERN.search(raw_line):
        return "P2_degraded"
    return "P3_non_urgent"


def classify_trigger_source(fields: dict) -> str:
    return fields.get("trigger_source", "log_kickoff")


def bypasses_governor(trigger_source: str, severity: str) -> bool:
    """The doc's mechanical bypass rule — no LLM call needed, tagged at
    ingestion. Deliberately a pure function of exactly these two fields,
    per the doc's own reasoning: 'no LLM call needed to classify.'"""
    return trigger_source == "customer_reported" and severity == "P1_outage"


def looks_suspicious(raw_line: str) -> bool:
    return any(p.search(raw_line) for p in _SUSPICIOUS_PATTERNS)


def classify_event(raw_line: str) -> Classification:
    fields = _extract_structured_fields(raw_line)
    severity = classify_severity(raw_line, fields)
    trigger_source = classify_trigger_source(fields)
    bypass = bypasses_governor(trigger_source, severity)
    suspicious = looks_suspicious(raw_line)

    reason_parts = [f"severity={severity}", f"trigger_source={trigger_source}"]
    if bypass:
        reason_parts.append("bypasses governor (customer_reported + P1_outage)")
    if suspicious:
        reason_parts.append("matched suspicious-content pre-filter")

    return Classification(
        severity=severity,
        trigger_source=trigger_source,
        bypasses_governor=bypass,
        looks_suspicious=suspicious,
        reason=", ".join(reason_parts),
    )
