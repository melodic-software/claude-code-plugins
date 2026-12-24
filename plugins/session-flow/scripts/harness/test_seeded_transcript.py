from __future__ import annotations

from pathlib import Path

import seeded_transcript


def test_transcripts_are_seeded_where_the_cli_reads_them():
    env = {"HOME": "/h", "CLAUDE_CONFIG_DIR": "/cfg"}
    folder = seeded_transcript.transcript_dir(Path("/srv/eval_root/.runs/x y"), env)
    assert folder == Path("/cfg/projects/-srv-eval-root--runs-x-y")
