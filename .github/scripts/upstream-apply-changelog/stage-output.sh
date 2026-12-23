#!/usr/bin/env bash
set -euo pipefail

: "${OUT:?}" "${RELEASE:?}" "${BASE_SHA:?}" "${GITHUB_OUTPUT:?}" "${ARTIFACT_NAME:?}"

rm -rf "${OUT:?}"
mkdir -p "$OUT/artifact" "$OUT/scan-only"

MAX_PLAN_BYTES=262144

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

has_output=false
plan_sha=""

plan=".work/claude-code-changelog/$RELEASE..$RELEASE/ci-plan.json"
if [[ -f "$plan" && ! -L "$plan" ]]; then
  cp "$plan" "$OUT/artifact/plan.json"
  size=$(wc -c <"$OUT/artifact/plan.json")
  if ((size > MAX_PLAN_BYTES)); then
    echo "::error::stage-output: plan.json is $size bytes, over cap $MAX_PLAN_BYTES"
    exit 1
  fi
  sum=$(sha256sum <"$OUT/artifact/plan.json")
  plan_sha="${sum%% *}"
  has_output=true

  mkdir -p "$tmp_dir/check-in"
  cp "$OUT/artifact/plan.json" "$tmp_dir/check-in/plan.json"
  IN="$tmp_dir/check-in" OUT="$tmp_dir/check-out" RELEASE="$RELEASE" BASE_SHA="$BASE_SHA" \
    bash "$(dirname "${BASH_SOURCE[0]}")/check-plan.sh"
  cp "$tmp_dir/check-in/publish.txt" "$OUT/scan-only/publish.txt"
fi

harness_problems_count=0
has_harness_problems=false
problems_src=".work/harness-problems.jsonl"
if [[ -f "$problems_src" && ! -L "$problems_src" ]]; then
  problems_size=$(wc -c <"$problems_src")
  if ((problems_size > 0 && problems_size <= 16384)); then
    harness_problems_json=$(node -e '
      const fs = require("node:fs");
      const raw = fs.readFileSync(process.argv[1], "utf8");
      const out = [];
      for (const line of raw.split(/\r?\n/)) {
        const trimmed = line.trim();
        if (!trimmed) continue;
        let text = trimmed;
        try {
          const obj = JSON.parse(trimmed);
          if (typeof obj === "string") {
            text = obj;
          } else if (obj && typeof obj === "object" && !Array.isArray(obj)) {
            const parts = [obj.kind, obj.path_or_tool, obj.detail].filter(v => typeof v === "string" && v.trim() !== "");
            text = parts.length ? parts.join(": ") : trimmed;
          }
        } catch {}
        const clean = text.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/[ \t\r\n]+/g, " ").trim().slice(0, 300);
        if (clean) out.push(clean);
        if (out.length >= 10) break;
      }
      process.stdout.write(JSON.stringify({ harnessProblems: out }));
    ' "$problems_src" 2>/dev/null || printf '{"harnessProblems":[]}')
    harness_problems_count=$(node -e 'const fs = require("node:fs"); const d = JSON.parse(fs.readFileSync(0, "utf8")); process.stdout.write(String(d.harnessProblems.length));' <<<"$harness_problems_json")
    if ((harness_problems_count > 0)); then
      printf '%s\n' "$harness_problems_json" >"$OUT/scan-only/harness-problems.json"
      has_harness_problems=true
    fi
  fi
fi

{
  echo "has-output=$has_output"
  echo "has-harness-problems=$has_harness_problems"
  echo "harness-problems=$harness_problems_count"
  echo "manifest=${ARTIFACT_NAME}|${plan_sha}"
} >>"$GITHUB_OUTPUT"
