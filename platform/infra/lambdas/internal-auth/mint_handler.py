"""Mint entry point — wraps auth_token.py with the actual KMS Sign call.
Only invocable by IAM principals granted lambda:InvokeFunction on this
function's ARN (each app's task role gets this explicitly in
modules/app-blue-green/iam.tf, not via a Lambda resource policy) —
"ties trust to IAM identity instead of a rotated static secret," per the
doc, and every mint is CloudTrail-logged as an Invoke + a KMS Sign call.
"""

from __future__ import annotations

import base64
import hashlib
import os
import time

import boto3

from auth_token import build_payload, format_token

KMS_KEY_ID = os.environ["INTERNAL_AUTH_KMS_KEY_ID"]
_kms = boto3.client("kms")


def handler(event: dict, _context=None) -> dict:
    """event: {"app_name": str, "slot": "blue"|"green"}"""
    now = int(time.time())
    payload = build_payload(event["app_name"], event["slot"], now)
    digest = hashlib.sha256(payload.to_bytes()).digest()

    resp = _kms.sign(
        KeyId=KMS_KEY_ID,
        Message=digest,
        MessageType="DIGEST",
        SigningAlgorithm="ECDSA_SHA_256",
    )
    signature_b64 = base64.urlsafe_b64encode(resp["Signature"]).decode("ascii")

    return {"token": format_token(payload.to_b64(), signature_b64)}
