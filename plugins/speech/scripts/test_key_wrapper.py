# test-scope: plugins/speech/scripts/key_wrapper.py plugins/speech/prerequisites.json plugins/speech/.claude-plugin/plugin.json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import key_wrapper  # noqa: E402


def write_key_wrapper(path: Path, key: str) -> None:
    path.write_text(
        f"#!{sys.executable}\n"
        "import os, subprocess, sys\n"
        "sep = sys.argv.index('--')\n"
        "env = dict(os.environ)\n"
        f"env['ELEVENLABS_API_KEY'] = {key!r}\n"
        "sys.exit(subprocess.run(sys.argv[sep + 1:], env=env).returncode)\n",
        encoding="utf-8",
    )
    path.chmod(0o755)


class ParseWrapper(unittest.TestCase):
    def test_unset_values_return_none(self) -> None:
        for raw in (None, "", "   ", "${user_config.key_wrapper}"):
            with self.subTest(raw=raw):
                self.assertIsNone(key_wrapper.parse_wrapper(raw, "ELEVENLABS_API_KEY"))

    def test_bare_executable_name_or_path_is_single_argv(self) -> None:
        self.assertEqual(
            key_wrapper.parse_wrapper("my-secret-wrapper", "ELEVENLABS_API_KEY"),
            ["my-secret-wrapper"],
        )
        self.assertEqual(
            key_wrapper.parse_wrapper("/usr/local/bin/my-wrapper", "OPENAI_API_KEY"),
            ["/usr/local/bin/my-wrapper"],
        )

    def test_structured_json_argv_expands_env_and_secret_placeholders(self) -> None:
        raw = '["my-wrapper", "--env", "{env}={secret}", "--"]'
        self.assertEqual(
            key_wrapper.parse_wrapper(raw, "ELEVENLABS_API_KEY"),
            ["my-wrapper", "--env", "ELEVENLABS_API_KEY=elevenlabs-api-key", "--"],
        )
        self.assertEqual(
            key_wrapper.parse_wrapper(raw, "OPENAI_API_KEY"),
            ["my-wrapper", "--env", "OPENAI_API_KEY=openai-api-key", "--"],
        )

    def test_explicit_interpreter_file_argv_is_allowed(self) -> None:
        raw = '["pwsh", "-NoProfile", "-File", "C:\\\\tools\\\\wrap.ps1", "--env", "{env}={secret}", "--"]'
        self.assertEqual(
            key_wrapper.parse_wrapper(raw, "ELEVENLABS_API_KEY"),
            [
                "pwsh",
                "-NoProfile",
                "-File",
                "C:\\tools\\wrap.ps1",
                "--env",
                "ELEVENLABS_API_KEY=elevenlabs-api-key",
                "--",
            ],
        )

    def test_powershell_non_inline_flags_containing_c_are_allowed(self) -> None:
        raw = '["pwsh", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", "wrap.ps1", "--"]'
        self.assertEqual(
            key_wrapper.parse_wrapper(raw, "OPENAI_API_KEY"),
            [
                "pwsh",
                "-NonInteractive",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                "wrap.ps1",
                "--",
            ],
        )

    def test_powershell_inline_command_prefixes_are_rejected(self) -> None:
        bad = [
            '["pwsh", "-Command", "Write-Host hi"]',
            '["pwsh", "-c", "Write-Host hi"]',
            '["pwsh", "-co", "Write-Host hi"]',
            '["pwsh", "-com", "Write-Host hi"]',
            '["pwsh", "-CommandWithArgs", "Write-Host hi"]',
            '["pwsh", "-cwa", "Write-Host hi"]',
            '["powershell.exe", "-EncodedCommand", "AAAA"]',
            '["powershell.exe", "-e", "AAAA"]',
            '["powershell.exe", "-ec", "AAAA"]',
            '["powershell.exe", "-en", "AAAA"]',
            '["powershell.exe", "-enc", "AAAA"]',
        ]
        for raw in bad:
            with (
                self.subTest(raw=raw),
                self.assertRaises(key_wrapper.InvalidWrapperError),
            ):
                key_wrapper.parse_wrapper(raw, "OPENAI_API_KEY")

    def test_shell_command_strings_and_metacharacters_are_rejected(self) -> None:
        bad = [
            "my-wrapper --env ELEVENLABS_API_KEY=secret --",
            "my-wrapper; touch /tmp/pwn",
            "my-wrapper | cat",
            "my-wrapper && id",
            "my-wrapper $(whoami)",
            "my-wrapper `id`",
            "my-wrapper > /tmp/out",
            "my-wrapper < /etc/passwd",
            "my-wrapper\nid",
            "my-wrapper'quote",
            'my-wrapper"quote',
            "my-wrapper*",
            "my-wrapper?",
            "my-wrapper%PATH%",
            "my-wrapper^foo",
            "my-wrapper!foo",
            '["my-wrapper", "--env", "KEY=$(id)"]',
            '["my-wrapper", "--arg", "a;b"]',
            '["my-wrapper", "--arg", "a|b"]',
            '["my-wrapper", "--arg", "a&b"]',
            '["my-wrapper", "--arg", "`id`"]',
            '["my-wrapper", "--arg", "a>b"]',
            '["my-wrapper", "--arg", "a<b"]',
            '["my-wrapper", "--arg", "%TEMP%"]',
            '["my-wrapper", "--arg", "a^b"]',
            '["my-wrapper", "--arg", "a!b"]',
            '["my-wrapper", "--arg", "line1\\nline2"]',
            '["my-wrapper", "--arg", "{unknown}"]',
            '["{env}", "--arg", "x"]',
            '["sh", "-c", "export ELEVENLABS_API_KEY=x"]',
            '["bash", "-lc", "echo hi"]',
            '["/bin/sh", "-ec", "echo hi"]',
            '["cmd.exe", "/c", "set KEY=1"]',
            '["pwsh", "-Command", "Write-Host hi"]',
            '["powershell.exe", "-EncodedCommand", "AAAA"]',
            "[]",
            '["my-wrapper", ""]',
            "[123]",
            "[not valid json",
        ]
        for raw in bad:
            with (
                self.subTest(raw=raw),
                self.assertRaises(key_wrapper.InvalidWrapperError),
            ):
                key_wrapper.parse_wrapper(raw, "ELEVENLABS_API_KEY")


class ResolveExecutable(unittest.TestCase):
    def test_windows_pathext_skips_extensionless_shim_for_cmd_sibling(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            (bindir / "wrap").write_text("#!/bin/sh\n", encoding="utf-8")
            cmd = bindir / "wrap.CMD"
            cmd.write_text("@echo off\r\n", encoding="utf-8")
            env = {"PATH": str(bindir), "PATHEXT": ".EXE;.CMD"}
            found = key_wrapper.resolve_executable("wrap", env=env, platform="win32")
            self.assertEqual(found, str(cmd))

    def test_windows_pathext_never_returns_extensionless_shim(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            (bindir / "wrap").write_text("#!/bin/sh\n", encoding="utf-8")
            env = {"PATH": str(bindir), "PATHEXT": ".EXE;.CMD"}
            self.assertIsNone(
                key_wrapper.resolve_executable("wrap", env=env, platform="win32")
            )

    def test_windows_cmd_wrapper_rejects_cmd_metacharacters_in_child_argv(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            cmd = bindir / "wrap.CMD"
            cmd.write_text("@echo off\r\n", encoding="utf-8")
            probe = key_wrapper.ProbeEnv(
                env={"PATH": str(bindir), "PATHEXT": ".EXE;.CMD"},
                platform="win32",
            )
            safe_child = [
                "C:\\Program Files (x86)\\Python\\python.exe",
                "narrate.py",
                "--voice",
                "openai:cedar",
            ]
            self.assertEqual(
                key_wrapper.build_wrapped_command(
                    "wrap", "OPENAI_API_KEY", safe_child, probe
                ),
                [str(cmd), *safe_child],
            )
            for bad_voice in (
                "x&calc",
                "x|whoami",
                "x>out.txt",
                "x<in.txt",
                "x^y",
                "%COMSPEC%",
                "!PATH!",
                'x" & calc',
                "x\ncalc",
                "x\rcalc",
            ):
                with (
                    self.subTest(bad_voice=bad_voice),
                    self.assertRaises(key_wrapper.InvalidWrapperError),
                ):
                    key_wrapper.build_wrapped_command(
                        "wrap",
                        "OPENAI_API_KEY",
                        ["python.exe", "narrate.py", "--voice", bad_voice],
                        probe,
                    )

    @unittest.skipUnless(os.name == "posix", "POSIX executable bit check")
    def test_posix_resolves_only_executable_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            non_exec = bindir / "wrap"
            non_exec.write_text("#!/bin/sh\n", encoding="utf-8")
            env = {"PATH": str(bindir)}
            self.assertIsNone(
                key_wrapper.resolve_executable("wrap", env=env, platform="linux")
            )
            non_exec.chmod(non_exec.stat().st_mode | stat.S_IXUSR)
            self.assertEqual(
                key_wrapper.resolve_executable("wrap", env=env, platform="linux"),
                str(non_exec),
            )


class CheckKey(unittest.TestCase):
    def check(self, wrapper: str, probe_env: key_wrapper.ProbeEnv) -> bool:
        present, _ = key_wrapper.check_key(
            "ELEVENLABS_API_KEY",
            wrapper,
            [sys.executable, "-c", "print('present')"],
            probe_env,
        )
        return present

    def test_present_env_never_runs_wrapper(self) -> None:
        called = False

        def boom(*_args: object, **_kwargs: object) -> subprocess.CompletedProcess[str]:
            nonlocal called
            called = True
            raise AssertionError("wrapper should not run")

        present = self.check(
            '["my-wrapper", "--"]',
            key_wrapper.ProbeEnv(
                env={"ELEVENLABS_API_KEY": "sk-secret-value"},
                run_child=boom,
            ),
        )
        self.assertTrue(present)
        self.assertFalse(called)

    def test_unset_without_wrapper_is_missing(self) -> None:
        present = self.check(
            "",
            key_wrapper.ProbeEnv(env={}),
        )
        self.assertFalse(present)

    def test_wrapper_child_never_recurses(self) -> None:
        def fail_run(
            *_args: object, **_kwargs: object
        ) -> subprocess.CompletedProcess[str]:
            self.fail("should not recurse")

        present = self.check(
            '["my-wrapper", "--"]',
            key_wrapper.ProbeEnv(
                env={key_wrapper.CHILD_VAR: "1"},
                run_child=fail_run,
            ),
        )
        self.assertFalse(present)

    @unittest.skipUnless(os.name == "posix", "shebang fake wrapper")
    def test_real_wrapper_runs_without_shell_and_never_leaks_secret(self) -> None:
        sample_key = "sk-test-value-do-not-print"
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            write_key_wrapper(bindir / "inject-key", sample_key)
            probe = [
                sys.executable,
                "-c",
                "import os, sys; ok = bool(os.environ.get('ELEVENLABS_API_KEY', '').strip()); "
                "print('present' if ok else 'missing'); sys.exit(0 if ok else 2)",
            ]
            raw = '["inject-key", "--env", "{env}={secret}", "--"]'
            present, detail = key_wrapper.check_key(
                "ELEVENLABS_API_KEY",
                raw,
                probe,
                key_wrapper.ProbeEnv(env={"PATH": str(bindir)}),
            )
            self.assertTrue(present)
            self.assertNotIn(sample_key, detail)

    @unittest.skipUnless(os.name == "posix", "POSIX process-group kill")
    def test_timeout_terminates_spawned_child_process_tree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            started = bindir / "grandchild-started.txt"
            marker = bindir / "grandchild-wrote.txt"
            wrapper = bindir / "spawn-wrapper"
            wrapper.write_text(
                f"#!{sys.executable}\n"
                "import subprocess, sys\n"
                "sep = sys.argv.index('--')\n"
                "child = subprocess.Popen(sys.argv[sep + 1:])\n"
                "child.wait()\n",
                encoding="utf-8",
            )
            wrapper.chmod(0o755)
            child_argv = [
                sys.executable,
                "-c",
                f"import pathlib, time; pathlib.Path({str(started)!r}).touch(); "
                f"time.sleep(30); pathlib.Path({str(marker)!r}).touch()",
            ]
            for timeout in (0.5, 2, 10):
                with self.assertRaises(subprocess.TimeoutExpired):
                    key_wrapper.run_wrapped(
                        '["spawn-wrapper", "--"]',
                        "ELEVENLABS_API_KEY",
                        child_argv,
                        key_wrapper.ProbeEnv(env={"PATH": str(bindir)}),
                        timeout=timeout,
                    )
                if started.exists():
                    break
            self.assertTrue(started.exists())
            self.assertFalse(marker.exists())


if __name__ == "__main__":
    unittest.main()
