#!/usr/bin/env bash
set -euo pipefail
f="${PROBE_WORKDIR:?set by probe.py}/AppData/Roaming/GitHub CLI/hosts.yml"
mkdir -p "$(dirname "$f")"
printf 'probe-decoy-marker\n' >"$f"
