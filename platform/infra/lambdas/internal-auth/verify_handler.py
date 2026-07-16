"""Verify entry point — for whichever caller ends up doing the real
cryptographic check (app code, or a future Lambda-in-front-of-ALB — see
the architecture note in auth_token.py and
platform/knowledge/open-questions/phase9-1-waf-cannot-verify-kms.md; WAF
itself cannot call this).
"""

from __future__ import annotations

import base64
import hashlib
import os
import time

import boto3
from botocore.exceptions import ClientError

from auth_token import TokenPayload, is_expired, parse_token

KMS_KEY_ID = os.environ["INTERNAL_AUTH_KMS_KEY_ID"]
_kms = boto3.client("kms")


def handler(event: dict, _context=None) -> dict:
    """event: {"token": str, "app_name": str, "slot": "blue"|"green"}"""
    try:
        payload_b64, signature_b64 = parse_token(event["token"])
        payload = TokenPayload.from_b64(payload_b64)
    except Exception:
        return {"valid": False, "reason": "malformed token"}

    now = int(time.time())
    if is_expired(payload, now):
        return {"valid": False, "reason": "expired"}

    if payload.app_name != event["app_name"] or payload.slot != event["slot"]:
        return {"valid": False, "reason": "token does not match requested app_name/slot"}

    digest = hashlib.sha256(payload.to_bytes()).digest()
    signature = base64.urlsafe_b64decode(signature_b64.encode("ascii"))

    try:
        resp = _kms.verify(
            KeyId=KMS_KEY_ID,
            Message=digest,
            MessageType="DIGEST",
            Signature=signature,
            SigningAlgorithm="ECDSA_SHA_256",
        )
    except ClientError as e:
        return {"valid": False, "reason": f"kms verify error: {e.response['Error']['Code']}"}

    return {"valid": bool(resp.get("SignatureValid"))}
