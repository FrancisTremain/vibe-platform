import pytest

from schema import SchemaError, parse_frontmatter


def test_parses_minimal_valid_frontmatter():
    md = """---
status: open
occurred_at: 2026-07-17
---

# Body
"""
    fm = parse_frontmatter(md)
    assert fm.status == "open"
    assert fm.occurred_at == "2026-07-17"
    assert fm.confidence is None
    assert fm.times_cited == 0
    assert fm.evidence == ()


def test_parses_full_frontmatter_with_evidence_list():
    md = """---
status: resolved
confidence: high
times_cited: 3
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-18
evidence: [platform/infra/foo.tf, platform/infra/bar.tf]
---

# Body
"""
    fm = parse_frontmatter(md)
    assert fm.status == "resolved"
    assert fm.confidence == "high"
    assert fm.times_cited == 3
    assert fm.evidence == ("platform/infra/foo.tf", "platform/infra/bar.tf")


def test_missing_required_field_raises():
    md = """---
confidence: high
---
"""
    with pytest.raises(SchemaError, match="status"):
        parse_frontmatter(md)


def test_invalid_status_raises():
    md = """---
status: bogus
occurred_at: 2026-07-17
---
"""
    with pytest.raises(SchemaError, match="invalid status"):
        parse_frontmatter(md)


def test_invalid_confidence_raises():
    md = """---
status: open
occurred_at: 2026-07-17
confidence: extremely-high
---
"""
    with pytest.raises(SchemaError, match="invalid confidence"):
        parse_frontmatter(md)


def test_no_frontmatter_block_raises():
    with pytest.raises(SchemaError, match="no frontmatter"):
        parse_frontmatter("# Just a heading, no frontmatter\n")


def test_real_knowledge_file_parses_cleanly():
    """Dogfooding: an actual file this project already wrote."""
    import pathlib

    real_file = (
        pathlib.Path(__file__).parent.parent.parent.parent.parent
        / "knowledge"
        / "assumptions"
        / "2026-07-17-no-unsupervised-apply.md"
    )
    fm = parse_frontmatter(real_file.read_text())
    assert fm.status == "resolved"
    assert fm.confidence == "high"
    assert len(fm.evidence) >= 1
