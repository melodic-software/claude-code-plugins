# test-scope: plugins/session-flow/scripts/*.py plugins/session-flow/skills/running-retro/scripts/observer.py lib/github-token-pattern.txt lib/transcript_reader.py

import base64
import importlib
import sys
import unittest
from itertools import product
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
sys.path.insert(0, str(SCRIPTS.parent / "skills/running-retro/scripts"))

observer = importlib.import_module("observer")
SECRET_SHAPES = importlib.import_module("save_point_schema").SECRET_SHAPES


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


STATELESS_HEADERS = (
    b64url(b'{"alg":"RS256","typ":"JWT"}'),
    b64url(b'{"kid":"k?~>","alg":"RS256","typ":"JWT"}'),
)
FAKE_PAYLOAD = b64url(b'{"sub":"FAKE-not-a-real-token","iat":0}')
FAKE_SIGNATURE = b64url(b"\xfb\xff\xfeFAKE signature, not a real token" * 9)


def stateless_jwt(header: str) -> str:
    return f"{header}.{FAKE_PAYLOAD}.{FAKE_SIGNATURE}"


class TokenRedaction(unittest.TestCase):
    def test_stateless_installation_token_is_protected_whole(self) -> None:
        starts = ("tok ", r"line\n", r"line\r", r"line\t")
        prefixes = ("ghs" + "_", "ghs" + "_123456_")
        for header, prefix, start in product(STATELESS_HEADERS, prefixes, starts):
            with self.subTest(header=header, prefix=prefix, start=start):
                self.check_token(prefix + stateless_jwt(header), start)

    def check_token(self, token: str, start: str) -> None:
        self.assertGreater(len(token), 500)
        text = f"{start}{token} z"
        matches = [
            match.group()
            for pattern, label in SECRET_SHAPES
            if label == "GitHub token" and (match := pattern.search(text))
        ]
        self.assertIn(token, matches)
        redacted = observer._redact(text)
        self.assertEqual(redacted, f"{start}<REDACTED: GitHub token> z")
        for fragment in (FAKE_PAYLOAD[:12], FAKE_SIGNATURE[-12:]):
            self.assertNotIn(fragment, redacted)
