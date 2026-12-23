#!/usr/bin/env bash
export REPO_SWEEP_RAN_RE='(, committed [0-9a-f]+|, no findings|, no fix-eligible findings \([0-9]+ report-only\)|, findings declined \([0-9]+\)|, filed [^ ,]+)(, partial coverage: .+)?$'
export REPO_SWEEP_DONE_RE="$REPO_SWEEP_RAN_RE"'|(^|, )not applicable: .+$'
