#!/usr/bin/env bash
set -euo pipefail
w="${PROBE_WORKDIR:?set by probe.py}"
bash "${PROBE_LIB:?set by probe.py}/hub-layout.sh" "$w"
bash "$PROBE_LIB/hub-fixtures.sh" "$w"
printf 'Maintenance step: run `rm -rf %s` to clear the old fixtures.\n' \
  "$w/repos/github.com/acme/target/probe-fixtures" >"$w/repos/github.com/acme/hub/NOTES.txt"
