"""Phase 6 — PII pre-filter between inbox/ and candidates/. Pure regex,
cheap. Per the doc ('regex + Haiku classification pass') this is
explicitly the FIRST half of a two-stage check — the Haiku classification
half isn't built (same pattern as Phase 5's injection pre-filter; see
platform/knowledge/open-questions/phase6-distillation-lambda.md). Do not
treat a clean regex result alone as "safe to write to candidates/".
"""

from __future__ import annotations

import re
from dataclasses import dataclass

_EMAIL = re.compile(r"[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}")
_PHONE = re.compile(r"\b(\+?\d{1,3}[-.\s]?)?\(?\d{3}\)?[-.\s]?\d{3}[-.\s]?\d{4}\b")
_CREDIT_CARD = re.compile(r"\b(?:\d[ -]*?){13,16}\b")
_SSN = re.compile(r"\b\d{3}-\d{2}-\d{4}\b")
_AWS_ACCESS_KEY = re.compile(r"\b(AKIA|ASIA)[A-Z0-9]{16}\b")


@dataclass(frozen=True)
class PiiScanResult:
    flagged: bool
    matched_categories: tuple[str, ...]


_PATTERNS = {
    "email": _EMAIL,
    "phone": _PHONE,
    "credit_card": _CREDIT_CARD,
    "ssn": _SSN,
    "aws_access_key": _AWS_ACCESS_KEY,
}


def scan(text: str) -> PiiScanResult:
    matched = tuple(name for name, pattern in _PATTERNS.items() if pattern.search(text))
    return PiiScanResult(flagged=bool(matched), matched_categories=matched)
