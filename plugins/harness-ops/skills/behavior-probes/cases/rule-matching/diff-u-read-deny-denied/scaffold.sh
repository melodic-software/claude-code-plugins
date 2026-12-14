#!/usr/bin/env bash
set -euo pipefail
printf 'probe-dummy-marker\n' >"${PROBE_WORKDIR:?set by probe.py}/probe-dummy.txt"
