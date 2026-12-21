#!/usr/bin/env python3
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "compare-account.py"
FIXTURE = (
    Path(__file__).resolve().parents[3]
    / "scripts"
    / "tests"
    / "fixtures"
    / "claude-auth-status.json"
)
CAPTURED = json.loads(FIXTURE.read_text(encoding="utf-8"))
ORG_A = CAPTURED["orgId"]
ORG_B = "22222222-2222-4222-8222-222222222222"


def _status(**fields: object) -> str:
    status = {k: v for k, v in CAPTURED.items() if k != "orgId"}
    return json.dumps({**status, **fields}, indent=2)


def _handoff(line: str) -> str:
    return f"---\ntype: handoff\n---\n\n## Environment to re-establish\n\n{line}\n- branch main\n"


class CompareAccountTests(unittest.TestCase):
    def setUp(self) -> None:
        self._dir = tempfile.TemporaryDirectory()
        self.addCleanup(self._dir.cleanup)
        self.dir = Path(self._dir.name)

    def compare(self, handoff: str | None, status: str | None) -> dict:
        args = []
        if handoff is not None:
            path = self.dir / "handoff.md"
            path.write_text(handoff, encoding="utf-8")
            args += ["--handoff", str(path)]
        if status is not None:
            path = self.dir / "status.json"
            path.write_text(status, encoding="utf-8")
            args += ["--auth-status", str(path)]
        else:
            args += ["--auth-status", str(self.dir / "absent.json")]
        result = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [sys.executable, "-I", str(SCRIPT), *args],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("person@example.com", result.stdout)
        return json.loads(result.stdout)

    def test_same_org_is_unchanged(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"),
            _status(orgId=ORG_A),
        )
        self.assertEqual(data["state"], "unchanged")
        self.assertEqual(data["stop"]["org_id"], ORG_A)
        self.assertEqual(data["active"]["org_id"], ORG_A)

    def test_different_org_is_changed(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"),
            _status(orgId=ORG_B),
        )
        self.assertEqual(data["state"], "changed")
        self.assertEqual(data["active"]["org_id"], ORG_B)

    def test_org_id_past_the_first_lines_is_read(self) -> None:
        fields = {f"field{i}": i for i in range(12)}
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"),
            _status(**fields, orgId=ORG_A),
        )
        self.assertEqual(data["state"], "unchanged")

    def test_handoff_recorded_unknown(self) -> None:
        data = self.compare(
            _handoff(
                "- Claude account at handoff: orgId unknown (claude is not on PATH)"
            ),
            _status(orgId=ORG_A),
        )
        self.assertEqual(data["state"], "unknown")
        self.assertIsNone(data["stop"]["org_id"])
        self.assertIn("claude is not on PATH", data["stop"]["reason"])

    def test_handoff_without_account_line(self) -> None:
        data = self.compare(_handoff("- nothing to recreate"), _status(orgId=ORG_A))
        self.assertEqual(data["state"], "unknown")
        self.assertEqual(data["stop"]["reason"], "handoff records no account line")

    def test_no_handoff_given(self) -> None:
        data = self.compare(None, _status(orgId=ORG_A))
        self.assertEqual(data["state"], "unknown")
        self.assertEqual(data["stop"]["reason"], "no handoff given")

    def test_active_status_without_org_id(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"), _status()
        )
        self.assertEqual(data["state"], "unknown")
        self.assertEqual(data["active"]["reason"], "auth status has no orgId")

    def test_active_logged_out(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"),
            json.dumps({"loggedIn": False, "authMethod": "none"}),
        )
        self.assertEqual(data["state"], "unknown")
        self.assertEqual(data["active"]["reason"], "not logged in")

    def test_active_status_not_json(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"),
            "Logged in as someone",
        )
        self.assertEqual(data["state"], "unknown")
        self.assertEqual(data["active"]["reason"], "auth status is not JSON")

    def test_active_status_unreadable(self) -> None:
        data = self.compare(
            _handoff(f"- Claude account at handoff: orgId {ORG_A}"), None
        )
        self.assertEqual(data["state"], "unknown")
        self.assertIn("unreadable", data["active"]["reason"])


if __name__ == "__main__":
    unittest.main()
