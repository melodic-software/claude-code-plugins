# test-scope: plugins/speech/scripts/*.py plugins/speech/scripts/pydeps.json plugins/speech/lib/prerequisites*.mjs plugins/speech/prerequisites.json plugins/speech/.claude-plugin/plugin.json
from __future__ import annotations

import contextlib
import io
import os
import shutil
import subprocess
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
from test_key_wrapper import write_key_wrapper  # noqa: E402  # outside-limit: Python finds sibling modules only after the path insert above

narrate: Any = _narrate


class CheckKeyMode(unittest.TestCase):
    def check_openai(self, env: dict[str, str], *args: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, env, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code: int = narrate.main(["--check-key", "openai", *args])
        return code, out.getvalue(), err.getvalue()

    def test_check_key_openai_reports_present_or_missing_without_printing_key(
        self,
    ) -> None:
        sample_key = "sk-openai-never-print"
        code, out, err = self.check_openai({"OPENAI_API_KEY": sample_key})
        self.assertEqual(code, 0)
        self.assertEqual(out.strip(), "present")
        self.assertNotIn(sample_key, out + err)

        code, out, err = self.check_openai({})
        self.assertEqual(code, 2)
        self.assertEqual(out.strip(), "missing")

    def test_check_key_rejects_shell_metacharacters(self) -> None:
        code, out, err = self.check_openai({}, "--key-wrapper", "wrap && whoami")
        self.assertEqual(code, 2)
        self.assertEqual(out.strip(), "missing")
        self.assertIn("key_wrapper", err)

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
            write_key_wrapper(bindir / "inject-el", sample_key)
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
            run_child = key_wrapper.ProbeEnv().run_child

            def report(env: dict[str, str]) -> subprocess.CompletedProcess[str]:
                return run_child(
                    [
                        node,
                        str(speech_root / "lib" / "prerequisites.mjs"),
                        "report",
                        "--plugin-root",
                        str(speech_root),
                    ],
                    env=env,
                    capture_output=True,
                    text=True,
                )

            without = report(base_env)
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tmissing\t",
                without.stdout,
            )
            with_wrap = report(
                {
                    **base_env,
                    "CLAUDE_PLUGIN_OPTION_KEY_WRAPPER": '["inject-el", "--env", "{env}={secret}", "--"]',
                }
            )
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tpresent\t",
                with_wrap.stdout,
            )
            self.assertNotIn(sample_key, with_wrap.stdout + with_wrap.stderr)


if __name__ == "__main__":
    unittest.main()
