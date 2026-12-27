#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
case "$mode" in
  deadline)
    mins="${TIMEOUT_MINUTES:-60}"
    [[ "$mins" =~ ^[1-9][0-9]*$ ]] || mins=60
    node -e '
      const fs = require("node:fs");
      const now = Date.now();
      const mins = Number(process.argv[1]);
      const started = new Date(now).toISOString().slice(0, 19) + "Z";
      const deadline = new Date(now + mins * 60_000).toISOString().slice(0, 19) + "Z";
      const out = `started-at=${started}\ndeadline-at=${deadline}\ntimeout-minutes=${mins}\n`;
      if (process.env.GITHUB_OUTPUT) fs.appendFileSync(process.env.GITHUB_OUTPUT, out);
      else process.stdout.write(out);
    ' "$mins"
    ;;
  report)
    jsonl="${PROBLEMS_JSONL:-.work/harness-problems.jsonl}"
    out_dir="${RUNNER_TEMP_DIR:-${RUNNER_TEMP:-/tmp}}"
    out_file="$out_dir/harness-problems.json"
    reporter="${REPORTER_SCRIPT:-.base/.github/scripts/upstream-apply-changelog/report-harness-problems.mjs}"
    if [[ -s "$jsonl" ]]; then
      jq -s '{harnessProblems: [.[0:10][] | (.summary // ((.kind // "other") + ": " + (.detail // ""))) | tostring | .[0:300]]}' \
        "$jsonl" >"$out_file" 2>/dev/null || true
    fi
    if [[ -s "$out_file" && -f "$reporter" ]]; then
      PROBLEMS_FILE="$out_file" node "$reporter" || true
    fi
    ;;
  *)
    echo "usage: leg-deadline-and-problems.sh <deadline|report>" >&2
    exit 2
    ;;
esac
