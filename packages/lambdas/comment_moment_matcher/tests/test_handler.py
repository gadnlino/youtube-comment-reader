import json
import os
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[3]
LIB = ROOT / "comment_moment_matcher" / "src"
sys.path.insert(0, str(LIB))
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

os.environ["EMBEDDING_PROVIDER"] = "fake"

from handler import lambda_handler  # noqa: E402


def test_handler_requires_comment():
    res = lambda_handler({"body": json.dumps({"segments": []})}, None)
    assert res["statusCode"] == 400


def test_handler_match_shape():
    body = {
        "comment": {"id": "c1", "text": "4:32 hilarious"},
        "segments": [
            {"text": "hello there friends on the internet today", "start": 0, "duration": 10},
            {"text": "something funny happened in production", "start": 250, "duration": 30},
        ],
        "min_chars": 10,
    }
    res = lambda_handler({"body": json.dumps(body)}, None)
    assert res["statusCode"] == 200
    payload = json.loads(res["body"])
    assert payload["method"] == "explicit_timestamp"
    assert payload["match"]["start"] == 272
    assert "candidates" in payload


def test_handler_prepare_with_inline_segments():
    body = {
        "action": "prepare",
        "video_id": "vid1",
        "segments": [
            {"text": "hello there friends on the internet today we talk", "start": 0, "duration": 20},
            {"text": "about something funny that happened later on", "start": 20, "duration": 20},
        ],
    }
    res = lambda_handler({"body": json.dumps(body)}, None)
    assert res["statusCode"] == 200
    payload = json.loads(res["body"])
    assert payload["video_id"] == "vid1"
    assert payload["chunk_count"] >= 1


def test_handler_ping():
    res = lambda_handler({"body": json.dumps({"action": "ping"})}, None)
    assert res["statusCode"] == 200
