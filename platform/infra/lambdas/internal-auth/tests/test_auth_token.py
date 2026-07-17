import pytest

from auth_token import (
    TOKEN_TTL_SECONDS,
    TokenPayload,
    build_payload,
    format_token,
    is_expired,
    parse_token,
)

NOW = 1_752_000_000


def test_build_payload_sets_ttl():
    payload = build_payload("widget-tracker", "blue", NOW)
    assert payload.expires_at == NOW + TOKEN_TTL_SECONDS
    assert payload.slot == "blue"


def test_build_payload_rejects_invalid_slot():
    with pytest.raises(ValueError):
        build_payload("widget-tracker", "purple", NOW)


def test_payload_roundtrips_through_b64():
    payload = build_payload("widget-tracker", "green", NOW)
    restored = TokenPayload.from_b64(payload.to_b64())
    assert restored == payload


def test_is_expired():
    payload = build_payload("widget-tracker", "blue", NOW)
    assert is_expired(payload, NOW) is False
    assert is_expired(payload, NOW + TOKEN_TTL_SECONDS) is False
    assert is_expired(payload, NOW + TOKEN_TTL_SECONDS + 1) is True


def test_format_and_parse_token_roundtrip():
    token = format_token("payload123", "sig456")
    payload_b64, sig_b64 = parse_token(token)
    assert payload_b64 == "payload123"
    assert sig_b64 == "sig456"


def test_parse_token_rejects_malformed_input():
    with pytest.raises(ValueError):
        parse_token("no-dot-here")
    with pytest.raises(ValueError):
        parse_token(".missing-payload")
    with pytest.raises(ValueError):
        parse_token("missing-signature.")
