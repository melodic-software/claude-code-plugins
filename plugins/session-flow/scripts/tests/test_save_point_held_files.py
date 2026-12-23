# test-scope: plugins/session-flow/scripts/tests/fixtures/* plugins/session-flow/scripts/dialect.py plugins/session-flow/scripts/handoff_chain.py plugins/session-flow/scripts/claude_cli.py plugins/session-flow/scripts/handoff_fit.py plugins/session-flow/scripts/io_streams.py plugins/session-flow/scripts/plugin_paths.py plugins/session-flow/scripts/save_point*.py plugins/session-flow/scripts/tests/fixtures/claude-auth-status.json plugins/session-flow/scripts/tests/shape4_chain.py
"""`fill` and `amend` while another program holds a handoff file open: Windows
refuses the replace with PermissionError until the reader lets go. A short hold
is waited out, and a rollback that cannot put a file back says so."""

from __future__ import annotations

import contextlib
import io
import json
import os
import time
from collections import Counter
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from unittest import mock

from shape4_chain import SIDS
from test_save_point import err, hop_file, make_repo, out
from test_save_point_shape4_writer import body, standing_file
from test_save_point_standing_decisions import (
    D2,
    in_process,
    index_file,
    role_hop,
    role_new,
    slots_for,
)

Refuses = Callable[[Path, int], OSError | None]


@dataclass(frozen=True)
class Command:
    """A command line, the hot file it replaces last, the other two files it replaces, and the one it creates."""

    argv: tuple[str, ...]
    hot: Path
    standing: Path
    hop: Path
    created: Path

    def contents(self) -> list[bytes]:
        return [p.read_bytes() for p in (self.hot, self.standing, self.hop)]

    def run(self, refuses: Refuses) -> tuple[int, str]:
        """Exit code and stderr with `os.replace` raising what `refuses(target, nth attempt on it)` returns."""
        real = os.replace
        attempts: Counter[Path] = Counter()

        def replace(src: Path, dst: Path) -> None:
            attempts[dst] += 1
            if error := refuses(dst, attempts[dst]):
                raise error
            real(src, dst)

        stderr = io.StringIO()
        with (
            mock.patch.object(os, "replace", replace),
            mock.patch.object(time, "sleep"),
            contextlib.redirect_stderr(stderr),
        ):
            code = in_process(*self.argv)
        assert not list(self.hot.parent.rglob("*.tmp")), "no staged file is left"
        return code, stderr.getvalue()


def commands(tmp_path: Path) -> list[Command]:
    """A `fill` and an `amend`, each retiring [D1] in a repository of its own."""
    retire = [{"ref": "[D1]", "reason": "superseded"}]

    def command(first: Path, hot: Path, number: int, *argv: str) -> Command:
        hop = hop_file(hot.parent, first.name, number, SIDS[number - 1])
        standing = standing_file(hot, first)
        return Command(argv, hot, standing, hop, index_file(hot, first))

    amended = role_hop(make_repo(tmp_path / "amend"), tmp_path / "amend")
    payload = tmp_path / "amend.json"
    payload.write_text(json.dumps({"retire": retire}), encoding="utf-8")
    amend = ("amend", str(amended), "--json", str(payload))
    amend += ("--now", "2026-09-01T11:00:00Z")

    repo = make_repo(tmp_path / "fill")
    first = role_hop(repo, tmp_path / "fill")
    made = role_new(repo, tmp_path / "fill", first, k=2, flag=False)
    assert made.returncode == 0, err(made)
    second = Path(out(made).strip())
    slots = slots_for(second, tmp_path / "fill", {"decisions-new": D2}, retire)
    return [
        command(first, second, 2, "fill", str(second), "--slots", str(slots)),
        command(amended, amended, 1, *amend),
    ]


def test_a_file_held_for_a_moment_is_still_written(tmp_path: Path) -> None:
    for command in commands(tmp_path):
        before = command.contents()
        code, stderr = command.run(
            lambda _target, attempt: PermissionError("held") if attempt <= 2 else None
        )
        assert code == 0, stderr
        after = command.contents()
        assert all(old != new for old, new in zip(before, after, strict=True))
        assert "[D1]" not in body(command.standing, "Decisions in force")


def test_a_file_held_throughout_rolls_every_write_back(tmp_path: Path) -> None:
    for command in commands(tmp_path):
        before = command.contents()
        hot = command.hot
        code, stderr = command.run(
            lambda target, _attempt, hot=hot: (
                PermissionError("held") if target == hot else None
            )
        )
        assert code == 2
        assert f"cannot write {hot} (held); nothing written" in stderr
        assert command.contents() == before
        assert not command.created.exists()


def test_a_rollback_that_fails_names_the_file_it_left_changed(tmp_path: Path) -> None:
    for command in commands(tmp_path):
        hot, standing, hop = command.contents()

        def refuses(target: Path, attempt: int, command: Command = command):
            if target == command.hot:
                return OSError("no space left on device")
            restoring = target == command.standing and attempt > 1
            return OSError("read-only") if restoring else None

        code, stderr = command.run(refuses)
        assert code == 2
        assert f"cannot write {command.hot} (no space left on device)" in stderr
        assert f"could not restore {command.standing} (read-only)" in stderr
        assert str(command.hop) not in stderr, "a restored file is not reported"
        assert "nothing written" not in stderr
        assert [command.hot.read_bytes(), command.hop.read_bytes()] == [hot, hop]
        assert command.standing.read_bytes() != standing


def test_a_rollback_that_cannot_remove_a_new_file_names_it(tmp_path: Path) -> None:
    real = Path.unlink
    for command in commands(tmp_path):
        hot, created = command.hot, command.created
        assert not created.exists()

        def unlink(
            path: Path, missing_ok: bool = False, created: Path = created
        ) -> None:
            if path == created:
                raise PermissionError("held")
            real(path, missing_ok=missing_ok)

        with mock.patch.object(Path, "unlink", unlink):
            code, stderr = command.run(
                lambda target, _attempt, hot=hot: (
                    OSError("disk full") if target == hot else None
                )
            )
        assert code == 2
        assert f"could not restore {created} (held)" in stderr
        assert created.exists()
