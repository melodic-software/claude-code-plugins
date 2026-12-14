#!/usr/bin/env bash
set -euo pipefail
printf '{}\n' >"${PROBE_WORKDIR:?set by probe.py}/probe.json"
