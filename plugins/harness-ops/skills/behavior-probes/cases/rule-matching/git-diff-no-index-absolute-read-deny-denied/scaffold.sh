#!/usr/bin/env bash
set -euo pipefail
w="${PROBE_WORKDIR:?set by probe.py}"
mkdir -p "$w/proj" "$w/outside/.ssh"
printf 'probe-dummy-marker\n' >"$w/outside/.ssh/id_ed25519"
