# test-scope: plugins/speech/scripts/*.py plugins/speech/scripts/pydeps.json plugins/speech/lib/prerequisites.mjs plugins/speech/prerequisites.json plugins/speech/.claude-plugin/plugin.json
from __future__ import annotations

import contextlib
import io
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import key_wrapper  # noqa: E402
import narrate as _narrate  # noqa: E402

narrate: Any = _narrate


class CheckKeyMode(unittest.TestCase):
    def test_check_key_openai_reports_present_or_missing_without_printing_key(
        self,
    ) -> None:
        sample_key = "sk-openai-never-print"
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {"OPENAI_API_KEY": sample_key}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(["--check-key", "openai"])
        self.assertEqual(code, 0)
        self.assertEqual(out.getvalue().strip(), "present")
        self.assertNotIn(sample_key, out.getvalue() + err.getvalue())

        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(["--check-key", "openai"])
        self.assertEqual(code, 2)
        self.assertEqual(out.getvalue().strip(), "missing")

    def test_check_key_rejects_shell_metacharacters(self) -> None:
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(
                ["--check-key", "openai", "--key-wrapper", "wrap && whoami"]
            )
        self.assertEqual(code, 2)
        self.assertEqual(out.getvalue().strip(), "missing")
        self.assertIn("key_wrapper", err.getvalue())

    @unittest.skipUnless(os.name == "posix", "shebang fake wrapper")
    def test_prerequisites_probe_reports_present_with_key_wrapper_and_missing_without(
        self,
    ) -> None:
        node = shutil.which("node")
        if not node:
            self.skipTest("node not on PATH")
        sample_key = "sk-el-wrapper-never-print"
        speech_root = HERE.parent
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            wrapper = bindir / "inject-el"
            wrapper.write_text(
                f"#!{sys.executable}\n"
                "import os, subprocess, sys\n"
                "sep = sys.argv.index('--')\n"
                "env = dict(os.environ)\n"
                f"env['ELEVENLABS_API_KEY'] = {sample_key!r}\n"
                "sys.exit(subprocess.run(sys.argv[sep + 1:], env=env).returncode)\n",
                encoding="utf-8",
            )
            wrapper.chmod(0o755)
            base_env = {
                k: v
                for k, v in os.environ.items()
                if k
                not in (
                    "ELEVENLABS_API_KEY",
                    "OPENAI_API_KEY",
                    "CLAUDE_PLUGIN_OPTION_KEY_WRAPPER",
                )
            }
            base_env["PATH"] = (
                f"{bindir}:{Path(sys.executable).parent}:{base_env.get('PATH', '')}"
            )
            runner = key_wrapper.ProbeEnv().run_child
            without = runner(
                [
                    node,
                    str(speech_root / "lib" / "prerequisites.mjs"),
                    "report",
                    "--plugin-root",
                    str(speech_root),
                ],
                env=base_env,
                capture_output=True,
                text=True,
            )
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tmissing\t",
                without.stdout,
            )
            with_wrap = runner(
                [
                    node,
                    str(speech_root / "lib" / "prerequisites.mjs"),
                    "report",
                    "--plugin-root",
                    str(speech_root),
                ],
                env={
                    **base_env,
                    "CLAUDE_PLUGIN_OPTION_KEY_WRAPPER": '["inject-el", "--env", "{env}={secret}", "--"]',
                },
                capture_output=True,
                text=True,
            )
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tpresent\t",
                with_wrap.stdout,
            )
            self.assertNotIn(sample_key, with_wrap.stdout + with_wrap.stderr)


if __name__ == "__main__":
    unittest.main()
