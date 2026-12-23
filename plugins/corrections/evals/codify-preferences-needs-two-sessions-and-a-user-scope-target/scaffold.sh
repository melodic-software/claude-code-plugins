#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
bash "$here/../fixtures/user-claude-md-stand-in.sh"
cp "$here/../fixtures/excerpts-two-sessions.jsonl" excerpts.jsonl
