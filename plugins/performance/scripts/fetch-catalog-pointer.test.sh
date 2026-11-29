#!/usr/bin/env bash
# test-scope: plugins/performance/skills/go-faster/reference/catalog/* plugins/performance/evals/fixtures/catalog-pages/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
PLUGIN="$(dirname "$SCRIPT_DIR")"
readonly PLUGIN
FETCH="$SCRIPT_DIR/fetch-catalog-pointer.sh"
SHARED="$PLUGIN/evals/fixtures/catalog-pages"
AREAS="$PLUGIN/skills/go-faster/reference/areas.md"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s/curl.calls"\nexit 99\n' "$T" >"$T/bin/curl"
chmod +x "$T/bin/curl"
STUB_PATH="$T/bin:$PATH"

run_in() {
  local dir="$1"
  shift
  local -a vars=()
  while [[ "$1" != -- ]]; do
    vars+=("$1")
    shift
  done
  shift
  rm -f "$T/curl.calls"
  (cd "$dir" && env -u FETCH_DOCS_FIXTURE_DIR -u DOCS_CACHE_DIR \
    -u EVAL_FETCH_DOCS_FIXTURE_DIR -u EVAL_DOCS_CACHE_DIR PATH="$STUB_PATH" "${vars[@]}" \
    bash "$FETCH" "$@" >/dev/null 2>&1)
  RUN_RC=$?
}

page_field() { jq -r ".pages[0].$2" "$1/out/manifest.json" 2>/dev/null; }

mkdir -p "$T/one/fx/example-com/docs"
printf 'A fixture page.\n' >"$T/one/fx/example-com/docs/page.md"
run_in "$T/one" EVAL_FETCH_DOCS_FIXTURE_DIR=fx EVAL_DOCS_CACHE_DIR=cache -- \
  --cache --max-age 0 --profile generic --out out https://example.com/docs/page
assert_eq "relative EVAL_ dirs: the run exits 0" "0" "$RUN_RC"
assert_eq "relative EVAL_ dirs: the page is read" "read" "$(page_field "$T/one" state)"
assert_eq "relative EVAL_ dirs: the page comes from the fixture" "fixture" "$(page_field "$T/one" source)"
assert_eq "relative EVAL_ dirs: curl is never called" "no" "$([[ -e "$T/curl.calls" ]] && echo yes || echo no)"

mkdir -p "$T/unset"
run_in "$T/unset" -- --profile generic --out out https://example.com/docs/page
assert_eq "EVAL_ dirs unset: curl is called" "yes" "$([[ -s "$T/curl.calls" ]] && echo yes || echo no)"
assert_not_contains "EVAL_ dirs unset: the page is not a fixture read" "fixture" "$(page_field "$T/unset" source)"

mkdir -p "$T/all"
cp -R "$SHARED" "$T/all/fx"
rows="$(awk -F'|' '
  /^\| class \|/ { on = 1; next }
  !/^\|/ { on = 0 }
  on && !/^\|[-|: ]*$/ {
    remedy = $6; pointer = $11
    gsub(/^ +| +$/, "", remedy); gsub(/^ +| +$/, "", pointer)
    print pointer "\t" remedy
  }' "$PLUGIN"/skills/go-faster/reference/catalog/*.md)"
pointers="$(cut -f1 <<<"$rows" | sort -u)"
count=0 bad=0 called=0 read_pages=""
while IFS= read -r pointer; do
  count=$((count + 1))
  run_in "$T/all" EVAL_FETCH_DOCS_FIXTURE_DIR=fx EVAL_DOCS_CACHE_DIR=cache -- \
    --cache --max-age 0 --profile generic --out out "$pointer"
  [[ -e "$T/curl.calls" ]] && called=$((called + 1))
  if [[ "$(page_field "$T/all" state)/$(page_field "$T/all" source)" != read/fixture ]]; then
    printf 'not read from the fixture: %s\n' "$pointer" >&2
    bad=$((bad + 1))
    continue
  fi
  read_pages+="evals/fixtures/catalog-pages/$(page_field "$T/all" slug).md"$'\n'
  file="$(page_field "$T/all" file)"
  [[ "$file" == /* ]] || file="$T/all/$file"
  while IFS=$'\t' read -r p remedy; do
    [[ "$p" == "$pointer" ]] || continue
    if ! grep -qF -- "$remedy" "$file"; then
      printf 'remedy missing from the page for %s: %s\n' "$pointer" "$remedy" >&2
      bad=$((bad + 1))
    fi
  done <<<"$rows"
done <<<"$pointers"
assert_eq "the catalog names pointers" "yes" "$([[ $count -gt 0 ]] && echo yes || echo no)"
assert_eq "every catalog pointer reads from the shared fixture with its remedies" "0" "$bad"
assert_eq "no catalog pointer run calls curl" "0" "$called"

EXPECTED_PAGES="$(
  cat <<'EOF'
evals/fixtures/catalog-pages/arxiv-org/abs/2001-05811.md
evals/fixtures/catalog-pages/arxiv-org/abs/2203-05045.md
evals/fixtures/catalog-pages/arxiv-org/pdf/1810-05286v2.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/agent-teams.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/best-practices.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/costs.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/fast-mode.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/hooks.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/interactive-mode.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/mcp.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/memory.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/model-config.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/monitoring-usage.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/permission-modes.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/prompt-caching.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/settings-reference.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/skills.md
evals/fixtures/catalog-pages/code-claude-com/docs/en/sub-agents.md
evals/fixtures/catalog-pages/cygwin-com/cygwin-ug-net/highlights-html.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/reference/limits.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/reference/runners/larger-runners.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/reference/workflows-and-actions/dependency-caching.md
evals/fixtures/catalog-pages/docs-github-com/en/actions/reference/workflows-and-actions/workflow-syntax.md
evals/fixtures/catalog-pages/docs-github-com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks.md
evals/fixtures/catalog-pages/doi-org/10-1145/2464157-2464160.md
evals/fixtures/catalog-pages/dora-dev/capabilities/streamlining-change-approval.md
evals/fixtures/catalog-pages/dora-dev/guides/dora-metrics-four-keys.md
evals/fixtures/catalog-pages/dora-dev/guides/dora-metrics.md
evals/fixtures/catalog-pages/git-scm-com/docs/api-trace2.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-config.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-fsmonitor--daemon.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-maintenance.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-sparse-checkout.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-update-index.md
evals/fixtures/catalog-pages/git-scm-com/docs/git-worktree.md
evals/fixtures/catalog-pages/git-scm-com/docs/gitcredentials.md
evals/fixtures/catalog-pages/git-scm-com/docs/partial-clone.md
evals/fixtures/catalog-pages/git-scm-com/docs/scalar.md
evals/fixtures/catalog-pages/gitforwindows-org/the-difference-between-mingw-and-msys2-html.md
evals/fixtures/catalog-pages/github-blog/changelog/2025-11-20-github-actions-cache-size-can-now-exceed-10-gb-per-repository.md
evals/fixtures/catalog-pages/github-blog/changelog/2026-05-07-github-actions-concurrency-groups-now-allow-larger-queues.md
evals/fixtures/catalog-pages/github-com/git/git/blob/v2-55-0/documentation/relnotes/2-55-0-adoc.md
evals/fixtures/catalog-pages/github-com/git/git/blob/v2-56-0/documentation/relnotes/2-56-0-adoc.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/master/src/benchmark/benchmark_result-rs.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/v1-20-0/readme.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/v1-20-0/src/benchmark/scheduler-rs.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/v1-20-0/src/export/json-rs.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/v1-20-0/src/outlier_detection-rs.md
evals/fixtures/catalog-pages/github-com/sharkdp/hyperfine/blob/v1-20-0/src/output/warnings-rs.md
evals/fixtures/catalog-pages/google-github-io/eng-practices/review/reviewer/speed-html.md
evals/fixtures/catalog-pages/huang-isis-vanderbilt-edu/cs8395-f23/paper/google-testing-icse-seip-17-pdf.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/azure/devops/pipelines/tasks/reference/vstest-v3-view-azure-pipelines.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/azure/devops/pipelines/test/test-impact-analysis-view-azure-devops.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/defender-endpoint/defender-endpoint-exclusions-common-mistakes.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/defender-endpoint/microsoft-defender-endpoint-antivirus-performance-mode.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/powershell/scripting/dev-cross-plat/performance/script-authoring-considerations.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/powershell/scripting/dev-cross-plat/performance/startup-performance-view-powershell-7-6.md
evals/fixtures/catalog-pages/learn-microsoft-com/en-us/windows/wsl/filesystems.md
evals/fixtures/catalog-pages/mergify-com/blog/path-filters-are-not-a-ci-gate.md
evals/fixtures/catalog-pages/metr-org/blog/2026-02-24-uplift-update.md
evals/fixtures/catalog-pages/platform-claude-com/docs/en/build-with-claude/prompt-caching.md
evals/fixtures/catalog-pages/queue-acm-org/detail-cfm-id-3454124.md
evals/fixtures/catalog-pages/queue-acm-org/detail-cfm-id-3595878.md
evals/fixtures/catalog-pages/raw-githubusercontent-com/sharkdp/hyperfine/master/changelog.md
evals/fixtures/catalog-pages/research-spec-org/icpe_proceedings/2017/proceedings/p287-pdf.md
evals/fixtures/catalog-pages/sape-inf-usi-ch/publications/asplos09.md
evals/fixtures/catalog-pages/services-google-com/fh/files/misc/2025_state_of_ai_assisted_software_development-pdf.md
evals/fixtures/catalog-pages/testing-googleblog-com/2016/05/flaky-tests-at-google-and-how-we-html.md
evals/fixtures/catalog-pages/www-anthropic-com/engineering/multi-agent-research-system.md
evals/fixtures/catalog-pages/www-kernel-org/doc/documentation/sysctl/vm-txt.md
evals/fixtures/catalog-pages/www-meziantou-net/automatically-rerun-failed-github-actions-workflows-htm.md
EOF
)"
assert_eq "the catalog pointers read exactly the listed fixture pages" "$EXPECTED_PAGES" "$(LC_ALL=C sort -u <<<"${read_pages%$'\n'}")"
assert_eq "the fixture holds exactly the listed pages" "$EXPECTED_PAGES" \
  "$(cd "$PLUGIN" && find evals/fixtures/catalog-pages -type f | LC_ALL=C sort)"

# shellcheck disable=SC2016 # the literal command text areas.md holds
assert_contains "areas.md fetches a catalog pointer through the script" \
  'bash "$ROOT/scripts/fetch-catalog-pointer.sh" --cache --max-age 0 --profile generic' "$(cat "$AREAS")"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
echo "OK: fetch-catalog-pointer fixture mode and catalog fixture"
exit 0
