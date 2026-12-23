#!/usr/bin/env bash
# test-scope: plugins/session-flow/scripts/parse_transcript.py
# test-scope: plugins/session-flow/scripts/transcript_reader.py plugins/session-flow/scripts/handoff_chain.py
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

source "../lib/python-probe.sh"

PY=""
python_probe::floor_interpreter_to PY

if [[ -z "$PY" ]]; then
  echo "SKIP: Python 3.10+ not found"
  exit 0
fi

if ! "$PY" -c 'import pytest' 2>/dev/null; then
  echo "SKIP: pytest not installed for $PY"
  exit 0
fi

exec "$PY" -m pytest tests/test_parse_transcript.py -q -p no:cacheprovider
