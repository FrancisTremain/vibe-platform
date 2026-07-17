from pii_scan import scan


def test_clean_text_not_flagged():
    result = scan("The governor Lambda rejects reservations once the window budget is spent.")
    assert result.flagged is False
    assert result.matched_categories == ()


def test_email_is_flagged():
    result = scan("Contact the on-call at oncall@example.com for details.")
    assert result.flagged is True
    assert "email" in result.matched_categories


def test_ssn_like_pattern_is_flagged():
    result = scan("SSN on file: 123-45-6789")
    assert result.flagged is True
    assert "ssn" in result.matched_categories


def test_aws_access_key_is_flagged():
    result = scan("Found a stray key AKIAIOSFODNN7EXAMPLE in a log line")
    assert result.flagged is True
    assert "aws_access_key" in result.matched_categories


def test_multiple_categories_can_match_at_once():
    result = scan("Reach me at test@example.com or 555-123-4567")
    assert "email" in result.matched_categories
    assert "phone" in result.matched_categories
