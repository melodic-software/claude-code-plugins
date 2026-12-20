"""Tests for --repo-dir across local findings.py subcommands."""

from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path

for _git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

FINDINGS = Path(__file__).resolve().parent / "findings.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures"
GIT = shutil.which("git") or "git"


def _run(
    args: list[str],
    *,
    cwd: Path,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [sys.executable, str(FINDINGS), *args],
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )


def _init_repo(repo: Path) -> None:
    repo.mkdir(parents=True, exist_ok=True)
    subprocess.run([GIT, "init", "-q"], cwd=repo, check=True)  # noqa: S603
    (repo / "tracked.txt").write_text("hello\n", encoding="utf-8")
    subprocess.run(  # noqa: S603
        [GIT, "-c", "core.autocrlf=false", "add", "tracked.txt"],
        cwd=repo,
        check=True,
    )


def _write_gh_shim(shim_dir: Path, body: str) -> dict[str, str]:
    shim_dir.mkdir(parents=True, exist_ok=True)
    gh = shim_dir / "gh"
    gh.write_text("#!/usr/bin/env bash\n" + body, encoding="utf-8")
    gh.chmod(gh.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    env = dict(os.environ)
    env["PATH"] = f"{shim_dir}{os.pathsep}{env.get('PATH', '')}"
    return env


def test_status_timing_repo_dir_matches_in_repo_run(tmp_path: Path) -> None:
    repo = tmp_path / "target-repo"
    outside = tmp_path / "outside"
    data_in = tmp_path / "data-in"
    data_out = tmp_path / "data-out"
    _init_repo(repo)
    outside.mkdir()

    inside = _run(
        ["status-timing", "--data", str(data_in), "--runs", "2"],
        cwd=repo,
    )
    assert inside.returncode == 0, inside.stderr
    in_doc = json.loads(inside.stdout)

    via_flag = _run(
        [
            "status-timing",
            "--data",
            str(data_out),
            "--runs",
            "2",
            "--repo-dir",
            str(repo),
        ],
        cwd=outside,
    )
    assert via_flag.returncode == 0, via_flag.stderr
    out_doc = json.loads(via_flag.stdout)

    assert out_doc["label"] == in_doc["label"]
    assert out_doc["command"] == in_doc["command"]
    assert out_doc["git_version"] == in_doc["git_version"]
    assert len(out_doc["samples_ms"]) == 2
    assert isinstance(out_doc["median_ms"], (int, float))

    bad_dir = _run(
        [
            "status-timing",
            "--data",
            str(data_out),
            "--runs",
            "1",
            "--repo-dir",
            str(tmp_path / "missing"),
        ],
        cwd=outside,
    )
    assert bad_dir.returncode != 0

    non_git = _run(
        [
            "status-timing",
            "--data",
            str(data_out),
            "--runs",
            "1",
            "--repo-dir",
            str(outside),
        ],
        cwd=outside,
    )
    assert non_git.returncode != 0


def test_pr_timing_repo_dir_runs_gh_in_target_repo(tmp_path: Path) -> None:
    repo = tmp_path / "target-repo"
    outside = tmp_path / "outside"
    _init_repo(repo)
    outside.mkdir()

    cwd_log = tmp_path / "gh-cwd.txt"
    pr_fixture = FIXTURES / "gh-pr-list.json"
    env = _write_gh_shim(
        tmp_path / "shim",
        f'pwd -P >> "{cwd_log}"\ncat "{pr_fixture}"\n',
    )

    inside = _run(["pr-timing", "--limit", "5"], cwd=repo, env=env)
    assert inside.returncode == 0, inside.stderr
    via_flag = _run(
        ["pr-timing", "--limit", "5", "--repo-dir", str(repo)],
        cwd=outside,
        env=env,
    )
    assert via_flag.returncode == 0, via_flag.stderr

    in_doc = json.loads(inside.stdout)
    out_doc = json.loads(via_flag.stdout)
    assert out_doc == in_doc
    assert out_doc["prs"] == 3
    assert out_doc["open_to_merge"]["samples"] == 3
    assert out_doc["first_review"]["samples"] == 1
    recorded = [
        Path(line).resolve()
        for line in cwd_log.read_text(encoding="utf-8").splitlines()
    ]
    assert recorded == [repo.resolve(), repo.resolve()]


def test_ci_timing_keeps_owner_repo_and_reads_timeouts_from_repo_dir(
    tmp_path: Path,
) -> None:
    repo = tmp_path / "target-repo"
    outside = tmp_path / "outside"
    _init_repo(repo)
    outside.mkdir()

    wf_dir = repo / ".github" / "workflows"
    wf_dir.mkdir(parents=True)
    (wf_dir / "require.yml").write_text(
        "name: PR Require Checks\n"
        "jobs:\n"
        "  resolve-unblock:\n"
        "    name: Resolve Unblock\n"
        "    timeout-minutes: 15\n",
        encoding="utf-8",
    )

    runs_fixture = FIXTURES / "gh-run-list.json"
    jobs_fixture = FIXTURES / "gh-run-jobs.json"
    env = _write_gh_shim(
        tmp_path / "shim",
        f'if [[ "$1" == "run" ]]; then\n'
        f'  cat "{runs_fixture}"\n'
        f"else\n"
        f'  cat "{jobs_fixture}"\n'
        f"fi\n",
    )

    res = _run(
        [
            "ci-timing",
            "--repo",
            "acme/widget",
            "--repo-dir",
            str(repo),
            "--now",
            "2026-11-28T22:38:32Z",
            "--top",
            "1",
            "--job-runs",
            "1",
        ],
        cwd=outside,
        env=env,
    )
    assert res.returncode == 0, res.stderr
    doc = json.loads(res.stdout)
    assert doc["repo"] == "acme/widget"
    assert doc["runs_listed"] == 300
    job = doc["workflows"][0]["slowest_jobs"][0]
    assert job["job"] == "`Resolve Unblock`"
    assert job["timeout_minutes"] == 15
    assert job["timeout_source"] == ".github/workflows/require.yml"
    assert job["headroom_ms"] == 15 * 60000 - 10000


def test_permission_counts_and_lint_catalog_accept_repo_dir(tmp_path: Path) -> None:
    repo = tmp_path / "target-repo"
    outside = tmp_path / "outside"
    _init_repo(repo)
    outside.mkdir()

    settings_dir = repo / ".claude"
    settings_dir.mkdir()
    (settings_dir / "settings.json").write_text(
        json.dumps({"permissions": {"ask": ["Bash(rm:*)"], "deny": ["Read(.env)"]}}),
        encoding="utf-8",
    )

    inside = _run(["permission-counts", "--file", ".claude/settings.json"], cwd=repo)
    via_flag = _run(
        [
            "permission-counts",
            "--repo-dir",
            str(repo),
            "--file",
            ".claude/settings.json",
        ],
        cwd=outside,
    )
    assert inside.returncode == 0, inside.stderr
    assert via_flag.returncode == 0, via_flag.stderr
    assert json.loads(via_flag.stdout) == json.loads(inside.stdout)

    catalog = repo / "catalog.md"
    catalog.write_text(
        "| class | area | cause | measure | remedy | accuracy_guard | fix_owner | confidence | candidate_only | pointer | as_of | recheck_trigger |\n"
        "|---|---|---|---|---|---|---|---|---|---|---|---|\n"
        "| fast-git | git | slow status | status-timing | enable cache | status matches | steps-for-you | HIGH | yes | https://example.com | 2026-12-01 | git release |\n",
        encoding="utf-8",
    )
    lint_res = _run(
        ["lint-catalog", "--repo-dir", str(repo), "catalog.md"], cwd=outside
    )
    assert lint_res.returncode == 0, lint_res.stdout + lint_res.stderr
