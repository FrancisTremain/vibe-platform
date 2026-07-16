"""Phase 9.1 — pure token payload logic, no AWS SDK. mint_handler.py and
verify_handler.py wrap this with the actual KMS Sign/Verify calls (not
unit tested here for the same reason as the governor Lambda's handler.py
— needs a real or mocked KMS key).

Important architecture note (see
platform/knowledge/open-questions/phase9-1-waf-cannot-verify-kms.md):
AWS WAF's Web ACL rules are declarative string/regex matches — they
cannot invoke KMS or verify a cryptographic signature per request. The
doc's "WAF rule requiring a valid X-Internal-Auth value" can only mean
WAF checks the header's *shape* (present, well-formed). The actual
signature check has to happen somewhere that can call KMS: the
application itself (each app verifies before honoring the force-target
semantics), or a Lambda in front of the ALB target group. This module's
`verify_payload`/`verify_handler` is written so either of those callers
can use it.
"""

from __future__ import annotations

import base64
import json
import time
from dataclasses import dataclass

TOKEN_TTL_SECONDS = 60


@dataclass(frozen=True)
class TokenPayload:
    app_name: str
    slot: str  # "blue" or "green"
    issued_at: int
    expires_at: int

    def to_bytes(self) -> bytes:
        return json.dumps(
            {
                "app_name": self.app_name,
                "slot": self.slot,
                "issued_at": self.issued_at,
                "expires_at": self.expires_at,
            },
            separators=(",", ":"),
            sort_keys=True,
        ).encode("utf-8")

    def to_b64(self) -> str:
        return base64.urlsafe_b64encode(self.to_bytes()).decode("ascii")

    @staticmethod
    def from_b64(encoded: str) -> "TokenPayload":
        data = json.loads(base64.urlsafe_b64decode(encoded.encode("ascii")))
        return TokenPayload(**data)


def build_payload(app_name: str, slot: str, now: int) -> TokenPayload:
    if slot not in ("blue", "green"):
        raise ValueError(f"slot must be 'blue' or 'green', got {slot!r}")
    return TokenPayload(
        app_name=app_name,
        slot=slot,
        issued_at=now,
        expires_at=now + TOKEN_TTL_SECONDS,
    )


def is_expired(payload: TokenPayload, now: int) -> bool:
    return now > payload.expires_at


def format_token(payload_b64: str, signature_b64: str) -> str:
    return f"{payload_b64}.{signature_b64}"


def parse_token(token: str) -> tuple[str, str]:
    payload_b64, _, signature_b64 = token.partition(".")
    if not payload_b64 or not signature_b64:
        raise ValueError("malformed token: expected '<payload>.<signature>'")
    return payload_b64, signature_b64
