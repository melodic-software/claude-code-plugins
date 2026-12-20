# test-scope: plugins/speech/prerequisites.json plugins/speech/requirements.txt
import contextlib
import email.message
import hashlib
import io
import json
import os
import shutil
import sys
import tempfile
import time
import unittest
import urllib.error
from pathlib import Path
from typing import Any
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import assets  # noqa: E402
import check  # noqa: E402

sys.modules.pop("pydeps", None)

REVISION = "abc123abc123abc123"


class Served(unittest.TestCase):
    """A fixture manifest served from a file:// source."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.data = self.tmp / "data"
        served = self.tmp / "served" / "resolve" / REVISION
        self.files = {
            "tokenizer.json": b'{"model": {"vocab": {}}}',
            "voices/af_test.bin": b"\x00" * 64,
        }
        for rel, body in self.files.items():
            (served / rel).parent.mkdir(parents=True, exist_ok=True)
            (served / rel).write_bytes(body)
        self.manifest: dict[str, Any] = {
            "source": (self.tmp / "served").as_uri(),
            "revision": REVISION,
            "files": {
                rel: {"sha256": hashlib.sha256(b).hexdigest(), "size": len(b)}
                for rel, b in self.files.items()
            },
        }


class Fetch(Served):
    def test_fetch_downloads_every_missing_file_then_nothing_is_missing(self):
        self.assertEqual(
            sorted(assets.missing(self.data, self.manifest)), sorted(self.files)
        )
        assets.fetch(self.data, self.manifest, log=io.StringIO())
        self.assertEqual(assets.missing(self.data, self.manifest), [])
        root = assets.assets_dir(self.data, self.manifest)
        self.assertEqual(root.name, f"kokoro-{REVISION[:12]}")
        self.assertEqual(
            (root / "voices/af_test.bin").read_bytes(), self.files["voices/af_test.bin"]
        )

    def test_a_hash_mismatch_keeps_nothing(self):
        self.manifest["files"]["tokenizer.json"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "tokenizer.json: sha256"):
            assets.fetch(self.data, self.manifest, log=io.StringIO())
        root = assets.assets_dir(self.data, self.manifest)
        self.assertFalse((root / "tokenizer.json").exists())
        self.assertEqual(list(root.glob("*.partial")), [])

    def test_an_unreachable_file_names_the_file_and_url(self):
        self.manifest["files"]["voices/gone.bin"] = {"sha256": "0" * 64, "size": 1}
        with self.assertRaisesRegex(
            RuntimeError, r"voices/gone.bin: download from .*gone.bin failed"
        ):
            assets.fetch(self.data, self.manifest, log=io.StringIO())

    def _siblings(self, models: Path) -> dict[str, Path]:
        month_ago = time.time() - 30 * 86400
        made: dict[str, Path] = {}
        for name in (
            "kokoro-000000000000",
            "kokoro-111111111111",
            "kokoro-222222222222",
            "notes",
        ):
            d = models / name
            (d / "voices").mkdir(parents=True)
            if name in ("kokoro-000000000000", "kokoro-111111111111"):
                (d / assets.USED_MARK).touch()
            if name != "kokoro-111111111111":
                for p in (d / assets.USED_MARK, d / "voices", d):
                    if p.exists():
                        os.utime(p, (month_ago, month_ago))
            made[name] = d
        return made

    def test_a_completed_fetch_removes_pins_unused_for_over_a_week(self):
        made = self._siblings(self.data / "models")
        assets.fetch(self.data, self.manifest, log=io.StringIO())
        self.assertEqual(
            sorted(p.name for p in (self.data / "models").iterdir()),
            sorted(
                [
                    "kokoro-111111111111",
                    "kokoro-222222222222",
                    "notes",
                    f"kokoro-{REVISION[:12]}",
                ]
            ),
            "a month-unused pin goes; a recent pin, an unmarked pin, a foreign name and the new pin stay",
        )
        self.assertTrue(
            (made["kokoro-222222222222"] / assets.USED_MARK).exists(),
            "a pin an older version left unmarked is marked on first sight",
        )

    def test_a_retired_pin_left_by_a_failed_removal_goes_on_the_next_fetch(self):
        retired = self.data / "models" / "kokoro-333333333333.retired-4242"
        (retired / "voices").mkdir(parents=True)
        assets.fetch(self.data, self.manifest, log=io.StringIO())
        self.assertFalse(
            retired.exists(), "a retired pin is already known unused, so no wait"
        )

    def test_a_pin_narration_used_this_week_stays(self):
        old = self._siblings(self.data / "models")["kokoro-000000000000"]
        assets.mark_used(old)
        month_ago = time.time() - 30 * 86400
        os.utime(old, (month_ago, month_ago))
        assets.fetch(self.data, self.manifest, log=io.StringIO())
        self.assertTrue(old.exists(), "a pin marked used today should stay")

    def test_a_failed_fetch_removes_nothing(self):
        made = self._siblings(self.data / "models")
        self.manifest["files"]["tokenizer.json"]["sha256"] = "0" * 64
        with self.assertRaises(RuntimeError):
            assets.fetch(self.data, self.manifest, log=io.StringIO())
        self.assertTrue(made["kokoro-000000000000"].exists())

    def test_a_file_of_the_wrong_size_counts_as_missing(self):
        assets.fetch(self.data, self.manifest, log=io.StringIO())
        (assets.assets_dir(self.data, self.manifest) / "tokenizer.json").write_bytes(
            b"{}"
        )
        self.assertEqual(assets.missing(self.data, self.manifest), ["tokenizer.json"])


class ModelDir(Served):
    """The model_dir option moves the kokoro-<revision> set; unset, the path is <data>/models as before."""

    def test_unset_keeps_the_data_directory_path(self):
        for unset in (None, "", "   ", "${user_config.model_dir}"):
            with self.subTest(unset=unset):
                self.assertEqual(
                    assets.assets_dir(self.data, self.manifest, unset),
                    self.data / "models" / f"kokoro-{REVISION[:12]}",
                )
                self.assertEqual(
                    assets.models_root(self.data, unset)[1], "plugin data directory"
                )

    def test_set_downloads_there_and_check_passes_against_it(self):
        shared = self.tmp / "shared-models"
        assets.fetch(self.data, self.manifest, log=io.StringIO(), model_dir=str(shared))
        self.assertTrue(
            (shared / f"kokoro-{REVISION[:12]}" / "tokenizer.json").is_file()
        )
        self.assertFalse((self.data / "models").exists())
        self.assertEqual(assets.missing(self.data, self.manifest, str(shared)), [])
        self.assertEqual(
            sorted(assets.missing(self.data, self.manifest)), sorted(self.files)
        )
        with mock.patch.object(assets, "manifest", lambda: self.manifest):
            status, _, detail = check.model_row(self.data, str(shared))
        self.assertEqual(status, "PASS")
        self.assertIn(str(shared), detail)
        self.assertIn("model_dir option", detail)

    def test_a_fetch_into_the_model_dir_option_removes_no_other_pin(self):
        shared = self.tmp / "shared-models"
        month_ago = time.time() - 30 * 86400
        other = shared / "kokoro-000000000000"
        other.mkdir(parents=True)
        (other / assets.USED_MARK).touch()
        for p in (other / assets.USED_MARK, other):
            os.utime(p, (month_ago, month_ago))
        assets.fetch(self.data, self.manifest, log=io.StringIO(), model_dir=str(shared))
        self.assertTrue(other.exists(), "a folder the user named is not pruned")

    def test_a_folder_that_cannot_be_created_exits_1_naming_it(self):
        blocked = self.tmp / "not-a-folder"
        blocked.write_text("", encoding="utf-8")
        err = io.StringIO()
        with (
            mock.patch.object(assets, "manifest", lambda: self.manifest),
            mock.patch.object(sys, "stderr", err),
        ):
            code = assets.main(
                ["fetch", "--data-dir", str(self.data), "--model-dir", str(blocked)]
            )
        self.assertEqual(code, 1)
        self.assertIn(
            f"the model folder {blocked / f'kokoro-{REVISION[:12]}'}", err.getvalue()
        )


class PinnedManifest(unittest.TestCase):
    def test_the_shipped_pin_holds_the_model_tokenizer_and_english_voices(self):
        m = assets.manifest()
        self.assertRegex(m["revision"], r"^[0-9a-f]{40}$")
        self.assertIn("onnx/model.onnx", m["files"])
        self.assertIn("tokenizer.json", m["files"])
        self.assertIn("af_heart", assets.voices(m))
        self.assertTrue(
            all(v[:2] in ("af", "am", "bf", "bm") for v in assets.voices(m))
        )
        for rel, meta in m["files"].items():
            self.assertRegex(meta["sha256"], r"^[0-9a-f]{64}$", rel)


class Check(unittest.TestCase):
    def prerequisites(self, entries):
        d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, d, True)
        path = d / "prerequisites.json"
        path.write_text(json.dumps({"requires": entries}), encoding="utf-8")
        return path

    def entry(self, **kw):
        return {
            "id": "espeak-ng",
            "kind": "cli",
            "need": "required",
            "for": ["skill:narrate"],
            "detect": {"any": ["espeak-ng"]},
            "degrade": "Narration stops.",
            "install": {"apt": "espeak-ng", "winget": "eSpeak-NG.eSpeak-NG"},
            **kw,
        }

    def test_a_missing_tool_fails_with_its_degrade_line_and_install_hints(self):
        rows = check.declared_rows(
            self.prerequisites([self.entry()]), which=lambda name: None
        )
        self.assertEqual(len(rows), 1)
        status, name, detail = rows[0]
        self.assertEqual((status, name), ("FAIL", "espeak-ng"))
        self.assertIn("Narration stops.", detail)
        self.assertIn("apt: espeak-ng; winget: eSpeak-NG.eSpeak-NG", detail)

    def test_a_found_tool_passes(self):
        rows = check.declared_rows(
            self.prerequisites([self.entry()]), which=lambda name: f"/bin/{name}"
        )
        self.assertEqual(rows, [("PASS", "espeak-ng", "/bin/espeak-ng")])

    def test_a_version_below_the_floor_fails(self):
        entry = self.entry(
            id="python",
            kind="runtime",
            detect={
                "any": ["python3"],
                "version": {
                    "args": ["-c", 'print("Python 3.10.1")'],
                    "pattern": r"Python ([0-9.]+)",
                    "min": "3.12",
                },
            },
        )
        rows = check.declared_rows(
            self.prerequisites([entry]), which=lambda name: sys.executable
        )
        self.assertEqual(rows[0][0], "FAIL")
        self.assertIn("is 3.10.1, below 3.12", rows[0][2])

    def test_kinds_other_than_cli_and_runtime_are_left_to_their_own_rows(self):
        entry = self.entry(
            id="numpy",
            kind="python-pkg",
            detect={"any": ["python3"], "import": "numpy"},
        )
        self.assertEqual(
            check.declared_rows(self.prerequisites([entry]), which=lambda name: None),
            [],
        )

    def test_the_shipped_file_declares_espeak_ng_with_hints_and_never_an_install_step(
        self,
    ):
        entries = {
            e["id"]: e
            for e in json.loads(check.PREREQUISITES.read_text(encoding="utf-8"))[
                "requires"
            ]
        }
        self.assertIn("espeak-ng", entries)
        self.assertIn("GPL", entries["espeak-ng"]["degrade"])
        self.assertTrue(
            {"apt", "brew", "winget"} <= set(entries["espeak-ng"]["install"])
        )
        self.assertEqual(entries["python"]["detect"]["version"]["min"], "3.12")

    def test_an_empty_data_dir_fails_the_package_and_model_rows(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(check.package_row(Path(tmp))[0], "FAIL")
            status, _, detail = check.model_row(Path(tmp))
        self.assertEqual(status, "FAIL")
        self.assertIn("/speech:setup apply install-model", detail)

    def test_key_probe_rows_report_pass_when_present_and_info_when_unset(self):
        sample_key = "sk-check-never-print"
        with mock.patch.dict(
            os.environ, {"ELEVENLABS_API_KEY": sample_key}, clear=True
        ):
            rows = {
                name: (status, detail)
                for status, name, detail in check.declared_rows(
                    which=lambda name: f"/bin/{name}"
                )
            }
        self.assertEqual(rows["elevenlabs-api-key"][0], "PASS")
        self.assertNotIn(sample_key, rows["elevenlabs-api-key"][1])
        self.assertEqual(rows["openai-api-key"][0], "INFO")


class OpenAIModelRow(unittest.TestCase):
    """The openai-model row against /v1/models/<id> answers captured from OpenAI (fixtures/openai-models.json)."""

    CAPTURED = json.loads(
        (HERE / "fixtures" / "openai-models.json").read_text(encoding="utf-8")
    )

    def row(self, case, model="gpt-realtime-2.1-mini", today="2026-11-29"):
        reply, seen = self.CAPTURED[case], []

        def fetch(req, timeout):
            seen.append((req.full_url, req.get_header("Authorization")))
            body = io.BytesIO(json.dumps(reply["body"]).encode())
            if reply["status"] != 200:
                raise urllib.error.HTTPError(
                    req.full_url, reply["status"], "", email.message.Message(), body
                )
            return contextlib.closing(body)

        result = check.openai_model_row(model, "sk-test", fetch=fetch, today=today)
        return result, seen

    def test_a_served_model_passes(self):
        (status, name, detail), seen = self.row("served")
        self.assertEqual((status, name), ("PASS", "openai-model"))
        self.assertEqual(
            seen,
            [
                (
                    "https://api.openai.com/v1/models/gpt-realtime-2.1-mini",
                    "Bearer sk-test",
                )
            ],
        )

    def test_a_model_with_a_future_shutdown_date_warns_naming_the_date(self):
        (status, _, detail), _ = self.row("retiring", "gpt-4o-mini-tts")
        self.assertEqual(status, "WARN")
        self.assertIn("shuts down on 2027-01-06", detail)

    def test_a_model_past_its_shutdown_date_fails(self):
        (status, _, detail), _ = self.row("retiring", "gpt-4o-mini-tts", "2027-01-06")
        self.assertEqual(status, "FAIL")
        self.assertIn("shut down on 2027-01-06", detail)

    def test_a_model_openai_no_longer_serves_fails(self):
        (status, _, detail), _ = self.row("missing", "no-such-model")
        self.assertEqual(status, "FAIL")
        self.assertIn("no longer serves no-such-model", detail)

    def test_no_key_sends_nothing(self):
        def fetch(req, timeout):
            raise AssertionError("no request without a key")

        status, _, _ = check.openai_model_row("gpt-realtime-2.1-mini", "", fetch=fetch)
        self.assertEqual(status, "INFO")

    def test_an_unreachable_api_warns_and_does_not_fail(self):
        def fetch(req, timeout):
            raise urllib.error.URLError("offline")

        status, _, detail = check.openai_model_row(
            "gpt-realtime-2.1-mini", "sk-test", fetch=fetch
        )
        self.assertEqual(
            (status, detail), ("WARN", "gpt-realtime-2.1-mini not checked: URLError")
        )


class CheckSummary(unittest.TestCase):
    def test_a_shutdown_warning_counts_as_to_act_on_not_as_optional_unset(self):
        out = io.StringIO()
        row = ("WARN", "openai-model", "gpt-4o-mini-tts shuts down on 2027-01-06")
        with (
            mock.patch.object(check, "declared_rows", lambda: []),
            mock.patch.object(check, "openai_model_row", lambda model, key: row),
            mock.patch.object(check, "package_row", lambda data: ("PASS", "p", "")),
            mock.patch.object(check, "model_row", lambda data, d: ("PASS", "m", "")),
            mock.patch("sys.stdout", out),
        ):
            code = check.main(["--data-dir", tempfile.mkdtemp()])
        self.assertEqual(code, 0)
        self.assertEqual(
            out.getvalue().splitlines()[-1],
            "2 passed, 0 failed, 1 to act on before it fails",
        )


if __name__ == "__main__":
    unittest.main()
