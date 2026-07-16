"""Phase 6 — frontmatter schema parsing/validation for
platform/knowledge/{candidates,patterns,anti-patterns,experiments}/
entries. Pure, no AWS/LLM calls.

Deliberately a minimal hand-rolled parser rather than a PyYAML dependency
— the frontmatter this project actually writes (see
platform/knowledge/CONTRIBUTING.md) is flat `key: value` pairs plus one
list field (`evidence`), which doesn't need a full YAML parser.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

REQUIRED_FIELDS = ("status", "occurred_at")
VALID_STATUSES = ("open", "resolved", "superseded")
VALID_CONFIDENCE = ("low", "medium", "high")

_FRONTMATTER_RE = re.compile(r"^---\n(.*?)\n---\n", re.DOTALL)


class SchemaError(ValueError):
    pass


@dataclass(frozen=True)
class Frontmatter:
    status: str
    confidence: str | None
    times_cited: int
    occurred_at: str
    last_reinforced_at: str | None
    evidence: tuple[str, ...]


def extract_frontmatter_block(markdown: str) -> str:
    match = _FRONTMATTER_RE.match(markdown)
    if not match:
        raise SchemaError("no frontmatter block found (expected --- ... --- at file start)")
    return match.group(1)


def parse_frontmatter(markdown: str) -> Frontmatter:
    block = extract_frontmatter_block(markdown)
    fields: dict = {}
    current_list_key = None

    for line in block.splitlines():
        if not line.strip():
            continue
        list_item_match = re.match(r"^\s*-\s*(.+)$", line)
        if list_item_match and current_list_key:
            fields.setdefault(current_list_key, []).append(list_item_match.group(1).strip())
            continue

        key_value_match = re.match(r"^(\w+):\s*(.*)$", line)
        if not key_value_match:
            continue
        key, value = key_value_match.group(1), key_value_match.group(2).strip()

        if value == "" or value == "[]":
            current_list_key = key
            if value == "[]":
                fields[key] = []
                current_list_key = None
            continue

        if value.startswith("[") and value.endswith("]"):
            inner = value[1:-1].strip()
            fields[key] = [v.strip() for v in inner.split(",") if v.strip()] if inner else []
            current_list_key = None
            continue

        fields[key] = value
        current_list_key = None

    for required in REQUIRED_FIELDS:
        if required not in fields:
            raise SchemaError(f"missing required frontmatter field: {required!r}")

    status = fields["status"]
    if status not in VALID_STATUSES:
        raise SchemaError(f"invalid status {status!r}, must be one of {VALID_STATUSES}")

    confidence = fields.get("confidence")
    if confidence is not None and confidence not in VALID_CONFIDENCE:
        raise SchemaError(f"invalid confidence {confidence!r}, must be one of {VALID_CONFIDENCE}")

    try:
        times_cited = int(fields.get("times_cited", 0))
    except ValueError as e:
        raise SchemaError(f"times_cited must be an integer: {e}") from e

    evidence = tuple(fields.get("evidence", []))

    return Frontmatter(
        status=status,
        confidence=confidence,
        times_cited=times_cited,
        occurred_at=fields["occurred_at"],
        last_reinforced_at=fields.get("last_reinforced_at"),
        evidence=evidence,
    )
