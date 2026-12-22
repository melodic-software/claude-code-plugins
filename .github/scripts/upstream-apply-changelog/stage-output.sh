#!/usr/bin/env bash
set -euo pipefail

: "${OUT:?}" "${RELEASE:?}" "${BASE_SHA:?}" "${TRUSTED:?}" "${GITHUB_OUTPUT:?}" "${ARTIFACT_NAME:?}"

rm -rf "${OUT:?}"
mkdir -p "$OUT/artifact" "$OUT/scan-only"

MAX_PLAN_BYTES=262144
MAX_BUNDLE_BYTES=393216

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

check_size() {
  local file="$1"
  local max="$2"
  local size
  size=$(wc -c <"$file")
  if ((size > max)); then
    echo "::error::stage-output: $file is $size bytes, over cap $max"
    exit 1
  fi
}

has_output=false
has_bundle=false
plan_sha=""
bundle_sha=""

plan=".work/claude-code-changelog/$RELEASE..$RELEASE/ci-plan.json"
if [[ -f "$plan" && ! -L "$plan" ]]; then
  cp "$plan" "$OUT/artifact/plan.json"
  check_size "$OUT/artifact/plan.json" "$MAX_PLAN_BYTES"
  sum=$(sha256sum <"$OUT/artifact/plan.json")
  plan_sha="${sum%% *}"
  has_output=true
fi

mapfile -t refs < <(git -c core.fsmonitor=false -c core.hooksPath=/dev/null for-each-ref --no-merged "$BASE_SHA" --format='%(refname)' "refs/heads/changelog/*/v$RELEASE")
if ((${#refs[@]})); then
  git -c core.fsmonitor=false -c core.hooksPath=/dev/null bundle create "$OUT/artifact/branches.bundle" "^$BASE_SHA" "${refs[@]}"
  check_size "$OUT/artifact/branches.bundle" "$MAX_BUNDLE_BYTES"
  sum=$(sha256sum <"$OUT/artifact/branches.bundle")
  bundle_sha="${sum%% *}"

  tmp_repo="$tmp_dir/inspect.git"
  git init --bare -q "$tmp_repo"
  git -C "$tmp_repo" fetch --quiet --no-tags --depth=1 --update-shallow "$TRUSTED" '+HEAD:refs/trusted/base'
  git -C "$tmp_repo" bundle unbundle "$OUT/artifact/branches.bundle" >"$tmp_dir/heads"
  mapfile -t unbundled_shas < <(awk '{ print $1 }' "$tmp_dir/heads")
  if ((${#unbundled_shas[@]} == 0)); then
    echo "::error::stage-output: branches.bundle unbundled zero refs for non-empty changelog branches"
    exit 1
  fi
  : >"$OUT/scan-only/staged-objects.txt"
  git -C "$tmp_repo" rev-list --objects "${unbundled_shas[@]}" --not "$BASE_SHA" |
    awk '{ print $1 }' |
    git -C "$tmp_repo" cat-file --batch >>"$OUT/scan-only/staged-objects.txt"
  has_bundle=true
  has_output=true
fi

if [[ "$has_output" == true ]]; then
  check_in="$tmp_dir/check-in"
  check_out="$tmp_dir/check-out"
  check_repo="$tmp_dir/check-repo"
  mkdir -p "$check_in" "$check_out"
  cp "$OUT/artifact"/* "$check_in/"
  git clone -q --depth 1 "file://$TRUSTED" "$check_repo"
  IN="$check_in" \
    OUT="$check_out" \
    REPO_DIR="$check_repo" \
    RELEASE="$RELEASE" \
    BASE_SHA="$BASE_SHA" \
    GITHUB_OUTPUT="$tmp_dir/check-gh-out" \
    bash "$(dirname "${BASH_SOURCE[0]}")/check-plan.sh"
  cp "$check_in/diffs.txt" "$OUT/scan-only/diffs.txt"
  cp "$check_in/publish.txt" "$OUT/scan-only/publish.txt"
fi

harness_problems_count=0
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
    printf '%s\n' "$harness_problems_json" >"$OUT/scan-only/harness-problems.json"
    harness_problems_count=$(node -e 'const d = JSON.parse(process.argv[1]); process.stdout.write(String(d.harnessProblems.length));' "$harness_problems_json")
    if ((harness_problems_count > 0)) && [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
      {
        printf '### Harness problems reported by upstream-apply-changelog\n\n'
        node -e '
          const d = JSON.parse(process.argv[1]);
          for (const p of d.harnessProblems) {
            const esc = p.replace(/[&<>`*_[\]|\\]/g, ch => ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : "\\" + ch);
            process.stdout.write("- " + esc + "\n");
          }
        ' "$harness_problems_json"
        printf '\n'
      } >>"$GITHUB_STEP_SUMMARY"
    fi
  fi
fi

{
  echo "has-output=$has_output"
  echo "has-bundle=$has_bundle"
  echo "harness-problems=$harness_problems_count"
  echo "manifest=${ARTIFACT_NAME}|${plan_sha}|${bundle_sha}"
} >>"$GITHUB_OUTPUT"
