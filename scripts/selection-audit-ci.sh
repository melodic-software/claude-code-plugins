#!/usr/bin/env bash
# Exit: 0 clean or selection gaps reported (visible via warning annotations,
#         step summary, and rollup job); 2 trace, selector, or usage error.
set -uo pipefail

usage() {
  cat <<'EOF'
Run scripts/selection-audit.sh trace for the scheduled/manual CI audit job,
separating selection-gap findings (exit 0 with ::warning annotations) from
trace/selector errors (exit 2).

Environment:
  RUNNER_TEMP          Artifact root directory (required).
  SHARD_INPUT          Optional explicit shard I/N; defaults to today's seventh.
  SUITES_INPUT         Optional space-separated suite paths.
  GITHUB_OUTPUT        Optional file to receive outcome, shard, gaps-count, explicit-suites.
  GITHUB_REPOSITORY    Optional owner/repo for run URL metadata.
  GITHUB_RUN_ID        Optional workflow run ID for run URL metadata.
  GITHUB_SERVER_URL    Optional GitHub server URL (default https://github.com).
  SELECTION_AUDIT_BIN  Optional path to selection-audit.sh (default scripts/selection-audit.sh).
EOF
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  "") ;;
  *)
    echo "selection-audit-ci: unknown argument: $1" >&2
    exit 2
    ;;
esac

command -v jq >/dev/null 2>&1 || {
  echo "selection-audit-ci: jq is required" >&2
  exit 2
}

audit_bin="${SELECTION_AUDIT_BIN:-scripts/selection-audit.sh}"
out_dir="${SELECTION_AUDIT_OUT:-${RUNNER_TEMP:?RUNNER_TEMP is required}/selection-audit}"
mkdir -p "$out_dir" || exit 2

read -ra suites <<<"${SUITES_INPUT:-}"
explicit_suites=false
day_idx="$(($(date -u +%s) / 86400 % 7))"
if [[ -n "${SUBSHARD:-}" && -n "${SUBSHARD_TOTAL:-}" ]]; then
  shard="$((day_idx * SUBSHARD_TOTAL + SUBSHARD))/$((7 * SUBSHARD_TOTAL))"
else
  shard="${day_idx}/7"
fi
if ((${#suites[@]} > 0)); then
  explicit_suites=true
  shard="0/1"
fi
shard="${SHARD_INPUT:-$shard}"

rc=0
bash "$audit_bin" trace --shard "$shard" --jobs "${SELECTION_AUDIT_JOBS:-4}" \
  --budget "${SELECTION_AUDIT_BUDGET:-1500}" --out "$out_dir" "${suites[@]}" || rc=$?

gaps_count=0
if [[ -f "$out_dir/gaps.tsv" ]]; then
  gaps_count=$(wc -l <"$out_dir/gaps.tsv")
  gaps_count=$((gaps_count + 0))
fi

outcome="error"
case "$rc" in
  0) outcome="clean" ;;
  1) outcome="gaps" ;;
  *) outcome="error" ;;
esac

commit="$(git rev-parse --short=9 HEAD 2>/dev/null || echo unknown)"
server_url="${GITHUB_SERVER_URL:-https://github.com}"
run_url=""
if [[ -n "${GITHUB_REPOSITORY:-}" && -n "${GITHUB_RUN_ID:-}" ]]; then
  run_url="${server_url}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
fi

jq -n \
  --arg shard "$shard" \
  --arg commit "$commit" \
  --arg run_url "$run_url" \
  --arg outcome "$outcome" \
  --argjson gaps_count "$gaps_count" \
  --argjson explicit_suites "$explicit_suites" \
  '{shard: $shard, commit: $commit, run_url: $run_url, outcome: $outcome, gaps_count: $gaps_count, explicit_suites: $explicit_suites}' \
  >"$out_dir/meta.json" || exit 2

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    printf 'outcome=%s\n' "$outcome"
    printf 'shard=%s\n' "$shard"
    printf 'gaps-count=%s\n' "$gaps_count"
    printf 'explicit-suites=%s\n' "$explicit_suites"
  } >>"$GITHUB_OUTPUT"
fi

case "$rc" in
  0)
    exit 0
    ;;
  1)
    if [[ -s "$out_dir/gaps.tsv" ]]; then
      awk -F'\t' '
        !($1 in reads) { order[++n] = $1 }
        { reads[$1] = reads[$1] (count[$1]++ ? ", " : "") $2 " (" $3 ")" }
        END {
          for (i = 1; i <= n; i++) {
            s = order[i]
            printf "::warning file=%s,title=Test-selection gap::%s reads %d file(s) whose change does not select it: %s. Declare each in a leading # test-scope: <glob>... (or // test-scope:) header comment on the suite (see scripts/affected-tests.sh --help).\n", s, s, count[s], reads[s]
          }
        }' "$out_dir/gaps.tsv"
    else
      echo "::warning title=Test-selection gaps found::scripts/selection-audit.sh reported selection gaps (exit 1); see the job summary."
    fi
    exit 0
    ;;
  *)
    echo "::error title=Selection audit trace error::scripts/selection-audit.sh failed with exit $rc (selector or setup error); see the job summary."
    exit "$rc"
    ;;
esac
