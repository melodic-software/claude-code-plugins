# test-scope: plugins/session-flow/.claude-plugin/plugin.json plugins/session-flow/skills/audit-sessions/scripts/tests/fixtures/multi/* plugins/session-flow/skills/audit-sessions/scripts/tests/fixtures/tracer/proj-a/tracer-0001.jsonl

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest
from conftest import (
    HASHED_INPUTS,
    LOCK,
    PLUGIN_ROOT,
    PLUGIN_SCRIPTS,
    SCRIPTS,
    collect_cli,
    config_env,
    envelope,
    run_cli,
)

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

STATE_KEY = SCRIPTS.parents[2] / "lib" / "state-key.sh"

TRACER_OUTPUT_TOKENS = 40 + 7


def test_tracer_end_to_end(data_dir, copy_fixture):
    root = copy_fixture("tracer")

    collected = collect_cli(data_dir, root)
    assert collected.returncode == 0, collected.stderr
    collect_env = envelope(collected)
    assert collect_env["schema"] == "audit-sessions.collect/v1"
    assert collect_env["data"]["ingested"] == 1

    swept = run_cli("sweep.py", "--data-dir", str(data_dir), "--format", "json")
    assert swept.returncode == 0, swept.stderr
    sweep_env = envelope(swept)
    assert sweep_env["schema"] == "audit-sessions.sweep/v1"
    assert sweep_env["data"]["window"]["sessions"] == 1
    assert sweep_env["data"]["metrics"]["tokens.main"]["value"] == TRACER_OUTPUT_TOKENS


def collect(
    data_dir: Path, root: Path, *extra: str, env: dict | None = None
) -> subprocess.CompletedProcess[str]:
    args = [
        sys.executable,
        str(PLUGIN_SCRIPTS / "collect.py"),
        "collect",
        *LOCK,
        "--data-dir",
        str(data_dir),
    ]
    return subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
        [*args, *extra],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root, env),
    )


def records(data_dir: Path) -> dict[str, dict]:
    return {
        p.stem: json.loads(p.read_text(encoding="utf-8"))
        for p in store_root(data_dir).glob("*/p-*/*.json")
    }


def store_root(data_dir: Path) -> Path:
    return data_dir / "audit-sessions" / "store" / "v2"


def diag_path(data_dir: Path) -> str:
    return max(
        store_root(data_dir).glob("diagnostics/*.json"),
        key=lambda p: p.stat().st_mtime_ns,
    ).as_posix()


def stored_path(path: Path) -> str:
    """A path as a record stores it: the home-directory prefix folds to `~`, as on Windows temp dirs."""
    home, text = str(Path.home()), str(path)
    return "~" + text[len(home) :] if text.startswith(home + os.sep) else text


def state_key(cwd: Path) -> str:
    bash = shutil.which("bash") or "bash"
    return subprocess.run(  # noqa: S603 -- test runs resolved bash on local state-key.sh
        [bash, str(STATE_KEY), "--root", str(cwd)],
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip()


def test_full_session_record(data_dir, multi):
    root, cwd_a = multi
    result = collect(data_dir, root)
    assert result.returncode == 0, result.stdout + result.stderr
    data = envelope(result)["data"]
    assert (data["scanned"], data["ingested"], data["failed"]) == (3, 3, [])
    assert data["unknown_record_types"] == {"future-thing": 1}
    assert data["redaction"]["excerpts_suppressed"] is False

    rec = records(data_dir)["sess-a1"]
    identity, worktree = state_key(cwd_a).rsplit("/", 1)
    assert rec["schema"] == "session-record/v2"
    assert "project_dir" not in rec and "proj-a" not in json.dumps(rec)
    assert rec["cwd"] == stored_path(cwd_a)
    assert (rec["repo_identity"], rec["worktree"]) == (identity, worktree)
    assert rec["cc_versions"] == ["2.1.286", "2.1.287"]
    assert rec["time"] == {
        "start": "2026-09-20T10:00:00Z",
        "end": "2026-09-20T10:30:05Z",
        "wall_clock_s": 1805,
        "active_s": 45,
        "active_gap_s": 1235,
        "turn_durations": 2,
        "idle_gaps_gt5m": 2,
        "idle_gaps_gt1h": 0,
        "human_gaps_gt5m": 2,
        "human_gaps_gt1h": 0,
        "thinking_ms": 1500,
    }
    assert rec["models"] == {
        "main": {"claude-opus-5-5": 7, "<synthetic>": 1},
        "sub": {"claude-haiku-4-5-20251001": 1},
    }
    assert rec["effort"] == {"main": {"high": 2}, "sub": {"low": 1}}
    assert rec["tokens"] == {
        "main": {
            "input": 170,
            "output": 142,
            "cache_read": 16000,
            "cache_creation": 300,
            "cache_creation_1h": 300,
            "cache_creation_5m": 0,
            "unique_messages": 8,
        },
        "sub": {
            "input": 50,
            "output": 8,
            "cache_read": 0,
            "cache_creation": 400,
            "cache_creation_1h": 0,
            "cache_creation_5m": 400,
            "unique_messages": 1,
        },
    }
    assert rec["cache_miss"] == {
        "reasons": {"ttl_expired": 1},
        "missed_input_tokens": 4000,
    }
    assert rec["rate_limit"] == {"types": {"five_hour": 1}, "usage_limit_notices": 1}
    assert rec["errors"] == {"rate_limit": 1}
    assert rec["tools"] == {
        "calls": 6,
        "by_name": {"Edit": 3, "Bash": 1, "Write": 1, "Skill": 1},
        "denials": {"permission-rule": 1},
        "user_rejected": 1,
        "interrupts": 1,
        "interrupts_sub": 1,
    }
    assert rec["edits"] == {
        "files": 2,
        "files_ge3": 1,
        "max_one_file": 3,
        "by_relpath": {"src/widget.py": 3, "README.md": 1},
    }
    assert rec["subagents"] == {
        "count": 1,
        "workflow_agents": 0,
        "by_type": {"Explore": 1},
        "by_model": {"claude-haiku-4-5-20251001": 1},
        "by_depth": {"1": 1},
        "dispatches": [
            {
                "agent_type": "Explore",
                "date": "2026-09-20",
                "turns": 1,
                "last_stop_reason": None,
                "hit_max_turns": False,
                "resumed_after_turn": 1,
                "resumed_after_max_turns": False,
            }
        ],
    }
    assert rec["stop_hooks"] == {
        "runs": 1,
        "ms_total": 150,
        "ms_p50": 150,
        "ms_p90": 150,
        "wait_ms_total": 100,
        "wait_ms_p50": 100,
        "wait_ms_p90": 100,
        "blocks": 0,
        "errors": 0,
    }
    assert rec["context"] == {
        "compactions": [
            {"trigger": "manual", "pre_tokens": 150000, "post_tokens": 20000}
        ],
        "compact_commands": 1,
        "clear_commands": 1,
        "started_with_clear": True,
    }
    assert rec["link_keys"] == {
        "custom_title": "widget work",
        "ai_title": None,
        "agent_name": "widget-agent",
        "first_ts": "2026-09-20T10:00:00Z",
    }
    assert rec["branches"] == ["feat/widget", "feat/widget-wt"]
    assert rec["prs"] == [{"repo": "example-org/widgets", "number": 42}]
    assert rec["permission"] == {"modes": {"default": 1, "auto": 1}, "changes": 1}
    assert rec["commands"] == {
        "slash": {"clear": 1, "compact": 1},
        "skills_model_invoked": {"testing:write": 1},
    }
    assert rec["human"]["turns"] == 4
    assert [
        (t["idx"], t["uuid"], t["words"], t["flags"]) for t in rec["human"]["flagged"]
    ] == [
        (1, "u8", 8, ["short-after-assistant", "lexicon-correction"]),
        (2, "u11", 3, ["short-after-assistant", "lexicon-correction", "frustration"]),
    ]
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [
        "no, that's wrong, use the existing store module",
        "ugh!! still failing",
    ]
    assert rec["unknown"] == {
        "record_types": {"future-thing": 1},
        "system_subtypes": {"mystery_subtype": 1},
    }
    assert rec["parse"] == {
        "files": 2,
        "lines": 39,
        "records": 39,
        "bad_lines": 0,
        "incomplete": 0,
        "unknown": 1,
    }
    assert rec["redaction"]["excerpts_suppressed"] is False
    assert rec["redaction"]["rules_skipped"] == 0
    assert rec["redaction"]["rules_loaded"] > 0
    assert rec["redaction"]["rules_version"]
    assert set(rec["fingerprint"]) == {
        "main_size",
        "main_mtime_ns",
        "head_sha256",
        "sub_count",
        "sub_size",
        "sub_mtime_ns",
        "wf_count",
        "wf_size",
        "wf_mtime_ns",
    }
    assert rec["fingerprint"]["sub_count"] == 1

    census = rec["census"]
    assert census["2.1.287|claude-opus-5-5"]["record_type:assistant"] == 8
    assert census["2.1.287|claude-opus-5-5"]["effort_value:high"] == 3
    assert census["2.1.287|claude-opus-5-5"]["key_path:assistant:message.id"] == 8
    assert (
        census["2.1.287|claude-opus-5-5"][
            "usage_key:cache_creation.ephemeral_1h_input_tokens"
        ]
        == 2
    )
    assert census["2.1.287|claude-haiku-4-5-20251001"]["record_type:assistant"] == 2
    assert census["2.1.287|<synthetic>"]["assistant_error:rate_limit"] == 1
    assert census["2.1.287|*"]["system_subtype:turn_duration"] == 2
    assert census["2.1.286|*"]["record_type:user"] == 1
    assert census["unknown|*"]["record_type:custom-title"] == 1


def append_record(path: Path, record: dict) -> None:
    with path.open("a", encoding="utf-8", newline="\n") as handle:
        handle.write(json.dumps(record) + "\n")


@pytest.mark.parametrize(
    "edit",
    [
        pytest.param(
            lambda rec: rec.update(collector_digest="0" * 64),
            id="other-collector-digest",
        ),
        pytest.param(
            lambda rec: rec.pop("excerpt_limits", None),
            id="written-before-excerpt-limits",
        ),
    ],
)
def test_record_from_another_collection_policy_is_reingested(data_dir, multi, edit):
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    (path,) = store_root(data_dir).glob("local/p-*/sess-a2.json")
    rec = json.loads(path.read_text(encoding="utf-8"))
    edit(rec)
    path.write_text(json.dumps(rec), encoding="utf-8")
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (1, 2)
    assert "excerpt_limits" in records(data_dir)["sess-a2"]


def test_record_without_digest_is_reingested_once(data_dir, multi):
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    (path,) = store_root(data_dir).glob("local/p-*/sess-a2.json")
    rec = json.loads(path.read_text(encoding="utf-8"))
    del rec["collector_digest"]
    path.write_text(json.dumps(rec), encoding="utf-8")
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (1, 2)
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (0, 3)
    rec = records(data_dir)["sess-a2"]
    assert rec["collector_version"] and len(rec["collector_digest"]) == 64


def collect_with(plugin: Path, data_dir: Path, root: Path, *extra: str) -> dict:
    script = plugin / "scripts" / "collect.py"
    args = [
        sys.executable,
        str(script),
        "collect",
        *LOCK,
        "--data-dir",
        str(data_dir),
        *extra,
    ]
    result = subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
        args,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root),
    )
    assert result.returncode == 0, result.stderr
    return envelope(result)["data"]


def counts(data: dict) -> tuple[int, int]:
    return data["ingested"], data["skipped_unchanged"]


def test_collector_inputs_are_the_listed_files():
    import collect as collector

    assert collector.COLLECTOR_INPUTS == HASHED_INPUTS


def change_code(path: Path) -> None:
    """A change to what the input does: a new statement, command or value, by the input's kind."""
    if path.suffix == ".json":
        data = json.loads(path.read_text(encoding="utf-8"))
        data["digest_probe"] = 1
        path.write_text(json.dumps(data, indent=2), encoding="utf-8")
        return
    with path.open("ab") as handle:
        handle.write(
            b"\n: digest-probe\n" if path.suffix == ".sh" else b"\n_digest_probe = 1\n"
        )


@pytest.mark.parametrize("relative", HASHED_INPUTS)
def test_change_to_a_collector_input_reingests_every_session(
    data_dir, multi, plugin_copy, relative
):
    root, _ = multi
    assert counts(collect_with(plugin_copy, data_dir, root)) == (3, 0)
    change_code(plugin_copy / relative)
    assert counts(collect_with(plugin_copy, data_dir, root)) == (3, 0)
    assert counts(collect_with(plugin_copy, data_dir, root)) == (0, 3)


PROBE_WITH_PROSE = '''

def _digest_probe(a, b):
    """A docstring the digest ignores."""
    # a comment the digest ignores
    return (a, b)
'''
PROBE_REFORMATTED = """

def _digest_probe(a,b):
    return (
        a,
        b,
    )
"""


def test_comment_docstring_and_format_edits_skip_every_session(
    data_dir, multi, plugin_copy
):
    root, _ = multi
    script = plugin_copy / "scripts" / "collect.py"
    source = script.read_text(encoding="utf-8")
    script.write_text(source + PROBE_WITH_PROSE, encoding="utf-8", newline="\n")
    assert counts(collect_with(plugin_copy, data_dir, root)) == (3, 0)
    script.write_text(source + PROBE_REFORMATTED, encoding="utf-8", newline="\n")
    assert counts(collect_with(plugin_copy, data_dir, root)) == (0, 3)
    assert counts(collect_with(plugin_copy, data_dir, root, "--force")) == (3, 0)


PY_BEFORE = '''"""Module docstring."""

import os  # trailing comment


def join(a, b):
    """Function docstring."""
    # a comment
    return os.path.join(a, b)


class Box:
    """Class docstring."""

    size = 1


async def wait():
    """Coroutine docstring."""
'''
PY_AFTER = """import os
def join(a,b):
    return os.path.join(
        a,
        b,
    )
class Box:
    size = 1
async def wait():
    pass
"""
SH_BEFORE = "#!/usr/bin/env bash\n# what it does\nset -uo pipefail\n\n  # an indented comment\necho hello\n"
SH_AFTER = "set -uo pipefail\necho hello\n"
JSON_BEFORE = '{"rules": [{"id": "a", "regex": "x+"}], "source_version": "v1"}'
JSON_AFTER = '{\n  "source_version": "v1",\n  "rules": [\n    {"regex": "x+", "id": "a"}\n  ]\n}\n'


def digest_of(monkeypatch, root: Path, relative: str, text: str) -> str:
    import collect as collector

    (root / relative).parent.mkdir(parents=True, exist_ok=True)
    (root / relative).write_text(text, encoding="utf-8", newline="\n")
    monkeypatch.setattr(collector, "PLUGIN_ROOT", root)
    return collector.collector_digest()


@pytest.mark.parametrize(
    "case",
    [
        pytest.param(
            (
                "scripts/collect.py",
                PY_BEFORE,
                PY_AFTER,
                PY_AFTER.replace("join(\n        a,\n        b,", "join(b, a"),
            ),
            id="python",
        ),
        pytest.param(
            (
                "lib/state-key.sh",
                SH_BEFORE,
                SH_AFTER,
                SH_AFTER.replace("hello", "goodbye"),
            ),
            id="shell",
        ),
        pytest.param(
            (
                "vendor/gitleaks/gitleaks-rules.json",
                JSON_BEFORE,
                JSON_AFTER,
                JSON_AFTER.replace("x+", "y+"),
            ),
            id="json",
        ),
    ],
)
def test_digest_ignores_prose_and_format_but_not_code(tmp_path, monkeypatch, case):
    relative, before, after, code_change = case
    original = digest_of(monkeypatch, tmp_path, relative, before)
    assert digest_of(monkeypatch, tmp_path, relative, after) == original
    assert digest_of(monkeypatch, tmp_path, relative, code_change) != original


@pytest.mark.parametrize(
    ("relative", "broken"),
    [
        ("scripts/collect.py", "def (:\n"),
        ("vendor/gitleaks/gitleaks-rules.json", '{"rules": ['),
    ],
)
def test_input_that_does_not_parse_hashes_its_bytes(
    tmp_path, monkeypatch, relative, broken
):
    first = digest_of(monkeypatch, tmp_path, relative, broken)
    assert digest_of(monkeypatch, tmp_path, relative, broken) == first
    assert digest_of(monkeypatch, tmp_path, relative, broken + " ") != first


def test_byte_order_mark_the_redactor_rejects_changes_the_json_digest(
    tmp_path, monkeypatch
):
    relative = "vendor/gitleaks/gitleaks-rules.json"
    plain = digest_of(monkeypatch, tmp_path, relative, JSON_BEFORE)
    assert digest_of(monkeypatch, tmp_path, relative, "\ufeff" + JSON_BEFORE) != plain


def test_missing_inputs_hash_without_raising(tmp_path, monkeypatch):
    import collect as collector

    monkeypatch.setattr(collector, "PLUGIN_ROOT", tmp_path)
    assert len(collector.collector_digest()) == 64


def test_plugin_version_change_alone_skips_every_session(data_dir, multi, plugin_copy):
    root, _ = multi
    assert counts(collect_with(plugin_copy, data_dir, root)) == (3, 0)
    manifest_path = plugin_copy / ".claude-plugin" / "plugin.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["version"] = "999.0.0"
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    assert counts(collect_with(plugin_copy, data_dir, root)) == (0, 3)
    assert records(data_dir)["sess-a1"]["collector_version"] != "999.0.0"
    assert counts(collect_with(plugin_copy, data_dir, root, "--force")) == (3, 0)
    assert records(data_dir)["sess-a1"]["collector_version"] == "999.0.0"


def test_excerpt_defaults_are_the_plugin_json_option_defaults(
    data_dir, multi, plugin_copy
):
    root, _ = multi
    manifest_path = plugin_copy / ".claude-plugin" / "plugin.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest["userConfig"]["audit_sessions_excerpt_chars"]["default"] = 17
    manifest["userConfig"]["audit_sessions_excerpt_words"]["default"] = 7
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    collect_with(plugin_copy, data_dir, root)
    assert records(data_dir)["sess-a1"]["excerpt_limits"] == {"chars": 17, "words": 7}


def test_line_ending_change_alone_skips_every_session(data_dir, multi, plugin_copy):
    root, _ = multi
    assert counts(collect_with(plugin_copy, data_dir, root)) == (3, 0)
    script = plugin_copy / "scripts" / "collect.py"
    lf = script.read_bytes().replace(b"\r\n", b"\n")
    script.write_bytes(lf.replace(b"\n", b"\r\n"))
    assert counts(collect_with(plugin_copy, data_dir, root)) == (0, 3)


AUDIT_DRIVER = """\
import json, os, runpy, sys
script, out = sys.argv[1], sys.argv[2]
opened, commands = set(), []
def hook(event, args):
    if event == "open" and isinstance(args[0], (str, bytes, os.PathLike)):
        opened.add(os.fsdecode(args[0]))
    elif event == "subprocess.Popen":
        argv = args[1]
        commands.append(argv if isinstance(argv, str) else " ".join(map(os.fsdecode, argv)))
sys.addaudithook(hook)
sys.path.insert(0, os.path.dirname(script))
sys.argv = [script, *sys.argv[3:]]
try:
    runpy.run_path(script, run_name="__main__")
except SystemExit:
    pass
opened.update(m.__file__ for m in list(sys.modules.values()) if getattr(m, "__file__", None))
with open(out, "w", encoding="utf-8") as handle:
    json.dump({"opened": sorted(opened), "commands": commands}, handle)
"""


def unhashed_plugin_files(
    plugin: Path, data_dir: Path, root: Path, tmp_path: Path
) -> set[str]:
    driver, out = tmp_path / "audit_driver.py", tmp_path / "touched.json"
    driver.write_text(AUDIT_DRIVER, encoding="utf-8")
    plugin = plugin.resolve()
    script = plugin / "scripts" / "collect.py"
    args = [
        sys.executable,
        str(driver),
        str(script),
        str(out),
        "collect",
        *LOCK,
        "--data-dir",
        str(data_dir),
    ]
    result = subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
        args,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root),
    )
    assert result.returncode == 0, result.stderr
    assert envelope(result)["data"]["ingested"] == 3
    trace = json.loads(out.read_text(encoding="utf-8"))
    commands = _normcase(" ".join(trace["commands"]))
    base = _normcase(str(plugin)) + os.sep
    touched = {
        _normcase(str(p))
        for p in plugin.rglob("*")
        if p.is_file() and _normcase(str(p)) in commands
    }
    touched.update(_normcase(str(Path(name).resolve())) for name in trace["opened"])
    relative = {
        Path(p[len(base) :]).as_posix()
        for p in touched
        if p.startswith(base) and "__pycache__" not in p
    }
    return relative - {
        casefold(p) for p in (*HASHED_INPUTS, ".claude-plugin/plugin.json")
    }


def _normcase(value: str) -> str:
    return value.replace("/", "\\").lower() if os.name == "nt" else value


def casefold(relative: str) -> str:
    """A relative path as `unhashed_plugin_files` reports it: posix separators, platform case folding."""
    return Path(_normcase(relative)).as_posix()


def test_every_plugin_file_collect_reads_is_hashed(data_dir, multi, tmp_path):
    root, _ = multi
    assert unhashed_plugin_files(PLUGIN_ROOT, data_dir, root, tmp_path) == set()


def test_unhashed_import_or_read_is_caught(data_dir, multi, plugin_copy, tmp_path):
    root, _ = multi
    scripts = plugin_copy / "scripts"
    (scripts / "extra.py").write_text("VALUE = 1\n", encoding="utf-8")
    (plugin_copy / "lib" / "rules.txt").write_text("x\n", encoding="utf-8")
    collect_py = scripts / "collect.py"
    source = collect_py.read_text(encoding="utf-8")
    hook = 'import extra  # noqa\n(PLUGIN_ROOT / "lib" / "rules.txt").read_text()\nSCHEMA = '
    collect_py.write_text(source.replace("SCHEMA = ", hook, 1), encoding="utf-8")
    assert unhashed_plugin_files(plugin_copy, data_dir, root, tmp_path) == {
        casefold("scripts/extra.py"),
        casefold("lib/rules.txt"),
    }


def write_session(root: Path, sid: str, turns: list[str]) -> None:
    lines = []
    for n, text in enumerate(turns):
        lines.append(
            {
                "type": "assistant",
                "uuid": f"a{n}",
                "timestamp": f"2026-09-25T10:{n:02d}:00Z",
                "message": {
                    "id": f"m{n}",
                    "model": "claude-opus-5-5",
                    "content": [{"type": "text", "text": "ok"}],
                },
            }
        )
        lines.append(
            {
                "type": "user",
                "uuid": f"u{n}",
                "timestamp": f"2026-09-25T10:{n:02d}:30Z",
                "promptSource": "typed",
                "message": {"role": "user", "content": text},
            }
        )
    project = root / "proj-r"
    project.mkdir(parents=True, exist_ok=True)
    (project / f"{sid}.jsonl").write_text(
        "".join(json.dumps(r) + "\n" for r in lines), encoding="utf-8", newline="\n"
    )


@pytest.mark.parametrize(
    ("excerpt_chars", "kept", "skipped"),
    [(240, 4096, 4097), (300, 4800, 4801)],
    ids=["floor-4096", "sixteen-times-excerpt-chars"],
)
def test_length_cap_is_the_larger_of_4096_and_16_excerpt_chars(
    data_dir, tmp_path, excerpt_chars, kept, skipped
):
    root = tmp_path / "projects"
    write_session(root, "sess-cap", ["x" * kept, "y" * skipped])
    assert (
        collect(data_dir, root, "--excerpt-chars", str(excerpt_chars)).returncode == 0
    )
    rec = records(data_dir)["sess-cap"]
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [
        "x" * excerpt_chars,
        None,
    ]
    assert rec["redaction"]["skipped_too_long"] == 1


def collect_failing_closed(
    data_dir: Path, root: Path, tmp_path: Path
) -> subprocess.CompletedProcess[str]:
    plugin = tmp_path / "plugin"
    (plugin / "scripts").mkdir(parents=True)
    shutil.copytree(PLUGIN_SCRIPTS.parent / ".claude-plugin", plugin / ".claude-plugin")
    for relative in HASHED_INPUTS:
        if relative.startswith("scripts/"):
            shutil.copy2(PLUGIN_SCRIPTS.parent / relative, plugin / "scripts")
    (plugin / "vendor" / "gitleaks").mkdir(parents=True)
    rules = {
        "rules": [{"id": "broken", "regex": "(unclosed", "keywords": []}],
        "source_version": "test",
    }
    (plugin / "vendor" / "gitleaks" / "gitleaks-rules.json").write_text(
        json.dumps(rules), encoding="utf-8"
    )

    script = plugin / "scripts" / "collect.py"
    return subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
        [sys.executable, str(script), "collect", *LOCK, "--data-dir", str(data_dir)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
        env=config_env(root),
    )


def test_skipped_redaction_rule_suppresses_excerpts_but_keeps_numbers(
    data_dir, multi, tmp_path
):
    root, _ = multi
    result = collect_failing_closed(data_dir, root, tmp_path)
    assert result.returncode == 1, result.stdout + result.stderr
    env = envelope(result)
    assert env["status"] == "warning"
    assert env["data"]["redaction"] == {
        "rules_loaded": 0,
        "rules_skipped": 1,
        "excerpts_suppressed": True,
        "skipped_too_long": 0,
    }
    rec = records(data_dir)["sess-a1"]
    assert rec["human"]["turns"] == 4
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [None, None]
    assert rec["redaction"]["excerpts_suppressed"] is True


def test_failing_closed_keeps_edit_counts_but_no_paths(data_dir, multi, tmp_path):
    root, _ = multi
    assert collect_failing_closed(data_dir, root, tmp_path).returncode == 1
    assert records(data_dir)["sess-a1"]["edits"] == {
        "files": 2,
        "files_ge3": 1,
        "max_one_file": 3,
        "by_relpath": {"<suppressed>": 4},
    }


def test_record_stored_while_failing_closed_is_reingested_once_redaction_works(
    data_dir, multi, tmp_path
):
    root, _ = multi
    assert collect_failing_closed(data_dir, root, tmp_path).returncode == 1
    data = envelope(collect(data_dir, root))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (3, 0)
    rec = records(data_dir)["sess-a1"]
    assert [t["excerpt"] for t in rec["human"]["flagged"]] == [
        "no, that's wrong, use the existing store module",
        "ugh!! still failing",
    ]
    assert rec["link_keys"]["custom_title"] == "widget work"


def test_record_stored_while_redaction_worked_is_reingested_once_it_fails_closed(
    data_dir, multi, tmp_path
):
    root, _ = multi
    assert collect(data_dir, root).returncode == 0
    data = envelope(collect_failing_closed(data_dir, root, tmp_path))["data"]
    assert (data["ingested"], data["skipped_unchanged"]) == (3, 0)
    assert [t["excerpt"] for t in records(data_dir)["sess-a1"]["human"]["flagged"]] == [
        None,
        None,
    ]


@pytest.mark.skipif(
    sys.platform == "win32", reason="the fake bash on PATH is a POSIX shell script"
)
def test_unusable_bash_gives_null_identity_and_one_warning(data_dir, multi, tmp_path):
    root, _ = multi
    shutil.rmtree(root / "proj-b")
    fake = tmp_path / "fakebin"
    fake.mkdir()
    (fake / "bash").write_text("#!/bin/sh\nexit 3\n", encoding="utf-8")
    (fake / "bash").chmod(0o755)
    (fake / "python3").symlink_to(shutil.which("python3"))
    env = {k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_GIT_BASH_PATH"}
    env["PATH"] = str(fake)
    result = collect(data_dir, root, env=env)
    assert result.returncode == 0, result.stdout + result.stderr
    assert {r["repo_identity"] for r in records(data_dir).values()} == {None}
    assert result.stderr.count("warning:") == 1


def test_lock_name_names_the_host_lock_a_reader_waits_on(data_dir, multi, tmp_path):
    import transcript_run

    root, _ = multi
    name = LOCK[1] + "-held"
    holder = transcript_run.local_lock(name)
    if holder.mechanism == "missing":
        holder.release()
        pytest.skip("no per-host lock on this platform")
    sources = tmp_path / "sources.json"
    sources.write_text(
        json.dumps(
            {
                "schema": "transcript-sources/v1",
                "defaults": {"lock_timeout_s": 0},
                "sources": [
                    {
                        "name": "host-a-wsl",
                        "host": "host-a",
                        "platform": "wsl",
                        "config_dir": str(root.parent),
                    },
                ],
            }
        ),
        encoding="utf-8",
    )
    args = [
        sys.executable,
        str(PLUGIN_SCRIPTS / "collect.py"),
        "collect",
        "--data-dir",
        str(data_dir),
        "--sources-file",
        str(sources),
    ]
    try:
        held = subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
            [*args, "--lock-name", name],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=60,
        )
        other = subprocess.run(  # noqa: S603 -- test invokes local collect.py with sys.executable
            [*args, *LOCK], capture_output=True, text=True, encoding="utf-8", timeout=60
        )
    finally:
        holder.release()
    gaps = envelope(held)["data"]["gaps"]
    assert (held.returncode, [(g["source"], g["kind"]) for g in gaps]) == (
        1,
        [("host-a-wsl", "busy")],
    )
    retry = gaps[0]["retry_argv"]
    assert retry[retry.index("--lock-name") + 1] == name and retry[-2:] == [
        "--source",
        "host-a-wsl",
    ]
    assert (other.returncode, envelope(other)["data"]["gaps"]) == (0, []), (
        other.stdout + other.stderr
    )


def test_concurrent_collectors_leave_valid_records(data_dir, multi):
    root, _ = multi
    args = [
        sys.executable,
        str(PLUGIN_SCRIPTS / "collect.py"),
        "collect",
        *LOCK,
        "--data-dir",
        str(data_dir),
    ]
    args += ["--force"]
    runs = [
        subprocess.Popen(  # noqa: S603 -- test invokes local collect.py with sys.executable
            args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=config_env(root)
        )
        for _ in range(2)
    ]
    for run in runs:
        run.communicate(timeout=60)
        assert run.returncode == 0, (
            "the second collector waits for the first one's host lock"
        )
    stored = records(data_dir)
    assert set(stored) == {"sess-a1", "sess-a2", "sess-b1"}
    assert {r["schema"] for r in stored.values()} == {"session-record/v2"}


def test_unusable_data_dir_exits_2_and_a_missing_projects_dir_is_a_gap(tmp_path, multi):
    root, _ = multi
    not_a_dir = tmp_path / "file"
    not_a_dir.write_text("x", encoding="utf-8")
    result = collect(not_a_dir, root)
    assert (result.returncode, envelope(result)["status"]) == (2, "error")
    result = collect(tmp_path / "data", tmp_path / "missing" / "projects")
    assert (result.returncode, envelope(result)["status"]) == (1, "warning")
    assert [(g["source"], g["kind"]) for g in envelope(result)["data"]["gaps"]] == [
        ("local", "unreadable")
    ]


@pytest.mark.skipif(
    sys.platform == "win32" or os.geteuid() == 0,
    reason="needs POSIX permissions that bind",
)
def test_unreadable_projects_dir_is_a_retryable_gap(data_dir, multi):
    root, _ = multi
    root.chmod(0)
    try:
        result = collect(data_dir, root)
    finally:
        root.chmod(0o755)
    assert (result.returncode, envelope(result)["status"]) == (1, "warning")
    (gap,) = envelope(result)["data"]["gaps"]
    assert (gap["kind"], gap["retry_argv"][-2:]) == (
        "unreadable",
        ["--source", "local"],
    )


def write_records(project: Path, sid: str, lines: list[dict]) -> Path:
    project.mkdir(parents=True, exist_ok=True)
    path = project / f"{sid}.jsonl"
    path.write_text(
        "".join(json.dumps(r) + "\n" for r in lines), encoding="utf-8", newline="\n"
    )
    return path


def turn(n: int, text: str, **fields) -> dict:
    return {
        "type": "user",
        "uuid": f"u{n}",
        "timestamp": f"2026-09-25T10:{n:02d}:30Z",
        "message": {"role": "user", "content": text},
        **fields,
    }


def reply(n: int, **fields) -> dict:
    return {
        "type": "assistant",
        "uuid": f"a{n}",
        "timestamp": f"2026-09-25T10:{n:02d}:00Z",
        "message": {
            "id": f"m{n}",
            "model": "claude-opus-5-5",
            "content": [{"type": "text", "text": "ok"}],
        },
        **fields,
    }


@pytest.mark.parametrize("source_kept", [True, False])
def test_orphaned_record_an_earlier_collector_stored_is_purged(
    data_dir, tmp_path, source_kept
):
    project = tmp_path / "projects" / "proj-o"
    write_records(project, "gold-0010", [turn(0, "current", promptSource="typed")])
    assert collect(data_dir, tmp_path / "projects").returncode == 0
    normal = next(store_root(data_dir).glob("local/p-*/gold-0010.json"))
    before = normal.read_bytes()
    orphan_id = "gold-0010.orphaned-1759500000000-cd34"
    stale = json.loads(before)
    stale["session_id"] = orphan_id
    (normal.parent / f"{orphan_id}.json").write_text(
        json.dumps(stale), encoding="utf-8"
    )
    if source_kept:
        write_records(project, orphan_id, [turn(0, "set aside", promptSource="typed")])
    result = collect(data_dir, tmp_path / "projects")
    assert result.returncode == 0, result.stdout + result.stderr
    assert set(records(data_dir)) == {"gold-0010"}
    assert normal.read_bytes() == before
    data = envelope(result)["data"]
    assert (
        data["purged_orphaned"],
        data["skipped_orphaned"],
        data["store_records"],
    ) == (1, int(source_kept), 1)
    assert (
        envelope(collect(data_dir, tmp_path / "projects"))["data"]["purged_orphaned"]
        == 0
    )


WIN_ENV = {
    "ProgramFiles": "C:\\Program Files",
    "PATH": 'C:\\Windows\\System32;"D:\\tools";C:\\Program Files\\WindowsApps',
}


@pytest.mark.parametrize(
    ("env", "platform", "present", "expected"),
    [
        (
            {**WIN_ENV, "CLAUDE_CODE_GIT_BASH_PATH": "E:\\git\\bin\\bash.exe"},
            "win32",
            {"E:\\git\\bin\\bash.exe", "C:\\Program Files\\Git\\bin\\bash.exe"},
            "E:\\git\\bin\\bash.exe",
        ),
        (
            {**WIN_ENV, "CLAUDE_CODE_GIT_BASH_PATH": "C:\\Windows\\System32\\bash.exe"},
            "win32",
            {
                "C:\\Windows\\System32\\bash.exe",
                "C:\\Program Files\\Git\\usr\\bin\\bash.exe",
            },
            "C:\\Program Files\\Git\\usr\\bin\\bash.exe",
        ),
        (
            WIN_ENV,
            "win32",
            {
                "C:\\Windows\\System32\\bash.exe",
                "C:\\Program Files\\WindowsApps\\bash.exe",
                "D:\\tools\\bash.exe",
            },
            "D:\\tools\\bash.exe",
        ),
        (WIN_ENV, "win32", {"C:\\Windows\\System32\\bash.exe"}, None),
        (
            {
                "CLAUDE_CODE_GIT_BASH_PATH": "/opt/other/bash",
                "PATH": "relative:/usr/local/bin",
            },
            "linux",
            {"/opt/other/bash", "/usr/local/bin/bash", "/bin/bash"},
            "/usr/local/bin/bash",
        ),
        ({"PATH": "/nowhere"}, "linux", {"/usr/bin/bash"}, "/usr/bin/bash"),
        ({"PATH": "/nowhere"}, "darwin", set(), None),
    ],
    ids=[
        "win-override",
        "win-override-relay",
        "win-path-skips-relays",
        "win-none",
        "posix-ignores-override",
        "posix-fallback",
        "posix-none",
    ],
)
def test_resolve_bash_follows_exec_bash_order(env, platform, present, expected):
    import session_record

    assert (
        session_record.resolve_bash(env, platform, exists=present.__contains__)
        == expected
    )
