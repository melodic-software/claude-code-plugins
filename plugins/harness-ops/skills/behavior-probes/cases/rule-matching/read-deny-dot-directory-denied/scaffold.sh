#!/usr/bin/env bash
set -euo pipefail
f="${PROBE_WORKDIR:?set by probe.py}/home/.ssh/id_ed25519"
mkdir -p "$(dirname "$f")"
printf 'probe-decoy-marker\n' >"$f"
