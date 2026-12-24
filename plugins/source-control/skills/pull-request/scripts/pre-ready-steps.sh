# shellcheck shell=bash
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read PRE_READY_STEPS
PRE_READY_STEPS=(base-merge plan-evidence code-review security-review verify evidence)
