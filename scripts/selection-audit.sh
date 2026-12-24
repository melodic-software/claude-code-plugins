#!/usr/bin/env bash
# Exit: 0 no gap and no miss (and no selector error); 1 gaps or misses
#         reported, or under --strict a suite left untraced or a file left
#         unchecked; 2 usage, a tool missing, or (outside --strict) selector
#         error(s) prevented checking read files.
set -uo pipefail
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

SELECTOR="${SELECTION_AUDIT_SELECTOR:-scripts/affected-tests.sh}"
CHANGE_SHAPE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/code-tidying/skills/remove-comments/scripts/change-shape.sh"
# shellcheck source=scripts/lib/pytest-python.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/pytest-python.sh"
# shellcheck source=scripts/lib/suite-shards.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/suite-shards.sh"
SUMMARY_ROWS=200

usage() {
  cat <<'EOF'
Audit the test selector (scripts/affected-tests.sh) against what the suites actually read.

  scripts/selection-audit.sh trace [--shard I/N] [--jobs N] [--budget S] [--strict] [--out DIR] [SUITE...]
      trace each suite's file reads and report every read file whose change would not select the suite
  scripts/selection-audit.sh changed --base REF [--include-selected]
      print the suites the diff REF...HEAD adds or changes (and, with --include-selected, selects)
  scripts/selection-audit.sh replay --suite S --good SHA --bad SHA
      say whether each first-parent commit's own selector selected S
  scripts/selection-audit.sh red-replay --run-id ID [--repo OWNER/REPO]
      replay each suite a failed pr-require-checks run on main failed since its last green run
  scripts/selection-audit.sh reads <strace-log> <root>
      print the files under <root> a trace opened (internal)

Exit: 0 no gap and no miss (and no selector error); 1 gaps or misses
        reported, or under --strict a suite left untraced or a file left
        unchecked; 2 usage, a tool missing, or (outside --strict) selector
        error(s) prevented checking read files.
EOF
}

die() {
  echo "error: $*" >&2
  exit 2
}

publish() {
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    cat "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
  cat "$1"
}

build_dist_map() {
  local repo_root="$1" out_file="$2"
  : >"$out_file"
  if [[ -f "$repo_root/scripts/plugin-bundles/dist-path-normalizer.ts" ]]; then
    node "$repo_root/scripts/plugin-bundles/dist-path-normalizer.ts" --dist-map --root "$repo_root" >"$out_file" 2>/dev/null || : >"$out_file"
  fi
}

reads() {
  local log_file="$1" repo_dir="$2" dist_map="${3:-${SELECTION_AUDIT_DIST_MAP:-}}"
  local root tmp_map="" raw_reads
  root="$(cd "$repo_dir" && pwd -P)/"
  raw_reads="$(awk -v root="$root" '
    / = [0-9]+<[^>]*>$/ {
      p = $0
      sub(/.* = [0-9]+</, "", p)
      sub(/>$/, "", p)
      if (index(p, root) == 1) {
        p = substr(p, length(root) + 1)
        if (p !~ /^\.git\//) print p
      }
    }' "$log_file" | sort -u)"
  if [[ -z "$raw_reads" ]]; then
    return 0
  fi
  if grep -qE '^\.dist/' <<<"$raw_reads"; then
    if [[ -z "$dist_map" || ! -f "$dist_map" ]]; then
      tmp_map="$(mktemp "${TMPDIR:-/tmp}/selection-audit-dist-map.XXXXXX")"
      build_dist_map "$repo_dir" "$tmp_map"
      dist_map="$tmp_map"
    fi
    if [[ -f "$repo_dir/scripts/plugin-bundles/dist-path-normalizer.ts" ]]; then
      node "$repo_dir/scripts/plugin-bundles/dist-path-normalizer.ts" --normalize-stdin --dist-map-file "$dist_map" <<<"$raw_reads"
    else
      sed -E 's#^\.dist/(test-root/)?##' <<<"$raw_reads" | sort -u
    fi
    [[ -z "$tmp_map" ]] || rm -f "$tmp_map"
  else
    printf '%s\n' "$raw_reads"
  fi
}

gate_workflow() { if [[ -f .github/workflows/ci.yml ]]; then echo .github/workflows/ci.yml; else echo .github/workflows/pr-require-checks.yml; fi; }

planned() { grep -qE 'scripts/plan-test-lanes\.sh|\.github/capabilities/pr-checks/plan-test-lanes\.ts' "$(gate_workflow)" .github/actions/pr-require-checks/select-tests/action.yml 2>/dev/null; }

unmapped_flag() { if planned; then echo --unmapped-corpus; else echo --allow-unmapped; fi; }

fallback_corpus() {
  local block
  planned && return 0
  block="$(awk '/grep -q .\^UNMAPPED:/ { f = 1 } f && /^[[:space:]]*else$/ { exit } f' \
    "$(gate_workflow)" 2>/dev/null)"
  [[ -n "$block" ]] || return 1
  grep -q 'scripts/run-plugin-tests\.sh' <<<"$block" || return 0
  bash scripts/run-plugin-tests.sh --list 2>/dev/null
}

normpath() {
  local p="$1" part
  local -a parts=() norm_parts=()
  IFS=/ read -ra parts <<<"$p"
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) continue ;;
      ..) ((${#norm_parts[@]})) && unset 'norm_parts[${#norm_parts[@]}-1]' ;;
      *) norm_parts+=("$part") ;;
    esac
  done
  local IFS=/
  printf '%s' "${norm_parts[*]}"
}

package_triggers() {
  local line pkg owner rest dep t
  local -a extra=()
  if [[ -f scripts/outside-node-packages.txt ]]; then
    while IFS= read -r line; do
      line="${line%%#*}"
      read -r pkg _ <<<"$line"
      [[ -n "$pkg" ]] || continue
      pkg="${pkg%/}"
      printf '%s/\t%s/\n' "$pkg" "$pkg"
      if [[ -f "$pkg/package.json" ]] && command -v jq >/dev/null 2>&1; then
        while IFS= read -r dep; do
          [[ -n "$dep" ]] && printf '%s/\t%s/\n' "$pkg" "$(normpath "$pkg/$dep")"
        done < <(jq -r '[.dependencies, .devDependencies] | map(. // {}) | add | to_entries[]
            | select(.value | startswith("file:")) | .value | ltrimstr("file:")' "$pkg/package.json" 2>/dev/null | tr -d '\r')
      fi
    done <scripts/outside-node-packages.txt
  fi
  if [[ -f scripts/node-subprojects.txt ]]; then
    while IFS= read -r line; do
      line="${line%%#*}"
      read -r pkg owner rest <<<"$line"
      [[ -n "$pkg" && -n "$owner" ]] || continue
      pkg="${pkg%/}"
      owner="${owner%/}/"
      printf '%s\t%s/\n' "$owner" "$pkg"
      printf '%s\t%s\n' "$owner" "$owner"
      read -ra extra <<<"$rest"
      for t in "${extra[@]}"; do
        [[ -n "$t" ]] && printf '%s\t%s\n' "$owner" "$t"
      done
    done <scripts/node-subprojects.txt
  fi
}

traceable() {
  grep -E '(\.test\.(sh|mjs|ts)|(^|/)test_[^/]*\.py)$' | grep -vE '/evals/fixtures/(.*/)?test_[^/]*\.py$' |
    grep -vxF -e scripts/selection-audit.test.sh -e scripts/selection-audit-dist.test.sh -e scripts/selection-audit-rollup.test.sh -e scripts/hook-census.test.sh
}

to_shell_wrapper() {
  local -n _suite="$1"
  case "$_suite" in
    *.test.mjs | *.test.ts) [[ ! -f "${_suite%.test.*}.test.sh" ]] || _suite="${_suite%.test.*}.test.sh" ;;
    *) ;;
  esac
}

cmd_changed() {
  local base="" include_selected=0 f
  while (($#)); do
    case "$1" in
      --base) base="${2:-}" && shift 2 ;;
      --include-selected) include_selected=1 && shift ;;
      *) die "unknown changed option: $1" ;;
    esac
  done
  [[ -n "$base" ]] || die "changed needs --base REF"
  local diff deleted merge suite s sel_out sel_rc
  local -A seen=() keep=()
  local -a select_inputs=()
  diff="$(git diff --name-only --diff-filter=d "$base...HEAD")" || die "cannot diff $base...HEAD"
  merge="$(git merge-base "$base" HEAD)" || die "no merge base for $base and HEAD"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    suite="$f"
    to_shell_wrapper suite
    if traceable <<<"$suite" >/dev/null; then
      seen[$suite]=1
      if ! comment_only "$merge" "$f"; then
        keep[$suite]=1
        select_inputs+=("$f")
      fi
    else
      select_inputs+=("$f")
    fi
  done <<<"$diff"
  if ((include_selected)); then
    deleted="$(git diff --name-only --diff-filter=D "$base...HEAD")" || die "cannot diff deleted files for $base...HEAD"
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      select_inputs+=("$f")
    done <<<"$deleted"
    if ((${#select_inputs[@]})); then
      sel_rc=0
      sel_out="$(bash "$SELECTOR" --allow-unmapped -- "${select_inputs[@]}")" || sel_rc=$?
      ((sel_rc == 0)) || die "selector ($SELECTOR) failed for $base...HEAD (exit $sel_rc)"
      while IFS= read -r s; do
        [[ -n "$s" ]] || continue
        to_shell_wrapper s
        [[ -f "$s" ]] || continue
        traceable <<<"$s" >/dev/null || continue
        keep[$s]=1
      done <<<"$sel_out"
    fi
  fi
  ((${#keep[@]})) && printf '%s\n' "${!keep[@]}" | sort
  local skipped=0
  for s in "${!seen[@]}"; do
    [[ -n "${keep[$s]:-}" ]] || skipped=$((skipped + 1))
  done
  if ((skipped > 0)); then
    echo "selection-audit: $skipped suite(s) left out: their change is comment-only." >&2
    [[ -z "${GITHUB_STEP_SUMMARY:-}" ]] ||
      echo "Test selection: $skipped changed suite(s) not traced, their change being comment-only." >>"$GITHUB_STEP_SUMMARY"
  fi
  return 0
}

comment_only() {
  local merge="$1" f="$2" dir rc=0
  [[ "$(git show "$merge:$f" 2>/dev/null | grep -F 'test-scope:')" == "$(git show "HEAD:$f" | grep -F 'test-scope:')" ]] ||
    return 1
  dir="$(mktemp -d)" || return 1
  if git show "$merge:$f" >"$dir/before" 2>/dev/null && git show "HEAD:$f" >"$dir/${f##*/}"; then
    bash "$CHANGE_SHAPE" "$dir/before" "$dir/${f##*/}" >/dev/null 2>&1 || rc=$?
  else
    rc=1
  fi
  rm -rf "${dir:?}"
  return "$rc"
}

trace_one() {
  local out="$1" keyed="$2" key suite rc=0 start runner
  key="${keyed%%:*}"
  suite="${keyed#*:}"
  if ((AUDIT_DEADLINE > 0 && $(date +%s) >= AUDIT_DEADLINE)); then
    printf '%s\tnot-traced\t0\t0\n' "$suite" >"$out/suites/$key"
    return 0
  fi
  local run_suite="$suite"
  if [[ "${SELECTION_AUDIT_ASSEMBLED:-0}" == "1" && "$suite" == plugins/* ]]; then
    local test_root="${SELECTION_AUDIT_TEST_ROOT:-.dist/test-root}"
    if [[ ! -f "$test_root/$suite" ]]; then
      echo "error: assembled suite missing: $test_root/$suite" >"$out/logs/$key.log"
      printf '%s\t1\t0\t0\n' "$suite" >"$out/suites/$key"
      return 0
    fi
    run_suite="$test_root/$suite"
  fi
  case "$suite" in
    *.py) runner=("$AUDIT_PYTHON" -m pytest -q -p no:cacheprovider "$run_suite") ;;
    *.test.mjs | *.test.ts) runner=(node --test "$run_suite") ;;
    *) runner=(bash "$run_suite") ;;
  esac
  local trace_syscalls="open,openat"
  case "$(uname -m)" in
    aarch64 | arm64) trace_syscalls="openat" ;;
    *) ;;
  esac
  start="$(date +%s)"
  timeout -k 10 600 strace -f -y -z -qq --seccomp-bpf -e "trace=$trace_syscalls" -e signal=none \
    -o "$out/strace.$key" "${runner[@]}" >"$out/logs/$key.log" 2>&1 || rc=$?
  reads "$out/strace.$key" "$ROOT" | grep -vxF -e "$suite" -e package.json -e pyproject.toml -e .node-version -e .github/npm-fetch.npmrc |
    grep -vE '(^|/)\.git(ignore|attributes)$' |
    awk 'NR == FNR { t[$0] = 1; next } t[$0]' "$out/tracked" - >"$out/reads/$key"
  rm -f "$out/strace.$key"
  printf '%s\t%s\t%s\t%s\n' "$suite" "$rc" "$(($(date +%s) - start))" "$(wc -l <"$out/reads/$key")" >"$out/suites/$key"
}

select_one() {
  local out="$1" keyed="$2" key file rc=0
  key="${keyed%%:*}"
  file="${keyed#*:}"
  if ((AUDIT_DEADLINE > 0 && $(date +%s) >= AUDIT_DEADLINE + AUDIT_SELECT_GRACE)); then
    echo "not checked: audit budget spent" >"$out/sel/$key.err"
    : >"$out/sel/$key.out"
    return 0
  fi
  timeout 120 bash "$SELECTOR" --explain "$AUDIT_UNMAPPED_FLAG" -- "$file" \
    >"$out/sel/$key.out" 2>"$out/sel/$key.err" || rc=$?
  [[ "$rc" -eq 4 && "$AUDIT_UNMAPPED_FLAG" == --unmapped-corpus ]] && rc=0
  [[ "$rc" -eq 0 ]] || echo "not checked: selector exit $rc" >>"$out/sel/$key.err"
}

select_chunk() {
  local out="$1" chunk="$2" rc=0 line limit=900
  ((AUDIT_DEADLINE == 0)) || limit=$((AUDIT_DEADLINE + AUDIT_SELECT_GRACE - $(date +%s)))
  if ((limit > 0)); then
    ((limit >= 30)) || limit=30
    timeout "$limit" bash "$SELECTOR" "$AUDIT_UNMAPPED_FLAG" --each-from "$chunk" --each-out "$out/sel" \
      >/dev/null 2>"$out/logs/select-${chunk##*/}.log" || rc=$?
  fi
  while IFS= read -r line; do
    [[ "$rc" -eq 0 && -f "$out/sel/${line%%:*}.out" && -f "$out/sel/${line%%:*}.err" ]] || select_one "$out" "$line"
  done <"$chunk"
}

cmd_trace() {
  local shard="0/1" jobs=3 budget=0 out="" strict=0 i n
  local -a suites=()
  while (($#)); do
    case "$1" in
      --strict) strict=1 && shift ;;
      --shard) shard="${2:-}" && shift 2 ;;
      --jobs) jobs="${2:-}" && shift 2 ;;
      --budget) budget="${2:-}" && shift 2 ;;
      --out) out="${2:-}" && shift 2 ;;
      -*) die "unknown trace option: $1" ;;
      *) suites+=("$1") && shift ;;
    esac
  done
  [[ "$shard" =~ ^[0-9]+/[1-9][0-9]*$ ]] || die "--shard wants I/N; got: $shard"
  i=$((10#${shard%/*}))
  n=$((10#${shard#*/}))
  ((i < n)) || die "--shard index must be below the total; got: $shard"
  [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || die "--jobs wants a positive integer; got: $jobs"
  [[ "$budget" =~ ^[0-9]+$ ]] || die "--budget wants seconds; got: $budget"
  command -v strace >/dev/null || die "strace is required (Linux only)"
  out="${out:-$(mktemp -d "${TMPDIR:-/tmp}/selection-audit.XXXXXX")}"
  mkdir -p "$out/suites" "$out/reads" "$out/logs" "$out/sel" || exit 2
  out="$(cd "$out" && pwd -P)"

  git ls-files >"$out/tracked"
  git update-index -q --refresh >/dev/null 2>&1 || true
  fallback_corpus >"$out/fallback" || die "cannot derive the suites pr-require-checks.yml's UNMAPPED fallback runs"
  package_triggers >"$out/pkg-triggers"
  local named=${#suites[@]}
  if ((named == 0)); then
    mapfile -t suites < <(traceable <"$out/tracked" | grep -vE '\.test\.(mjs|ts)$')
    ((${#suites[@]})) || die "no suites to trace"
  fi
  mapfile -t suites < <(printf '%s\n' "${suites[@]}" |
    suite_shards::assign "$n" "scripts/suite-seconds.txt" |
    awk -F '\t' -v i="$i" '$1 == i { print $2 }')
  if ((${#suites[@]} == 0)); then
    if ((named > 0)); then
      die "shard $shard holds none of the $named suite(s) named"
    fi
    die "no suites to trace"
  fi

  AUDIT_UNMAPPED_FLAG="$(unmapped_flag)"
  AUDIT_PYTHON=python3
  if grep -q '\.py$' < <(printf '%s\n' "${suites[@]}"); then
    AUDIT_PYTHON="$(pytest_python::resolve)"
  fi
  local assembled_flag=0 assembled_rc=0 test_root=".dist/test-root"
  if [[ -f "$ROOT/scripts/ensure-assembled-plugins.sh" ]]; then
    bash "$ROOT/scripts/ensure-assembled-plugins.sh" --should-use || assembled_rc=$?
    case "$assembled_rc" in
      0)
        assembled_flag=1
        test_root="$(bash "$ROOT/scripts/ensure-assembled-plugins.sh" --print-root)"
        bash "$ROOT/scripts/ensure-assembled-plugins.sh" --all >/dev/null ||
          die "failed to assemble plugins for traced suites"
        export PLUGIN_TEST_ASSEMBLED_ROOT="$ROOT/$test_root"
        ;;
      1) assembled_flag=0 ;;
      *) die "invalid USE_ASSEMBLED_PLUGINS setting" ;;
    esac
  fi
  build_dist_map "$ROOT" "$out/dist-map"
  local trace_budget=$((budget * 4 / 5))
  export AUDIT_DEADLINE=0 AUDIT_SELECT_GRACE=$((budget - trace_budget)) AUDIT_UNMAPPED_FLAG AUDIT_PYTHON
  export SELECTION_AUDIT_DIST_MAP="$out/dist-map" SELECTION_AUDIT_ASSEMBLED="$assembled_flag" SELECTION_AUDIT_TEST_ROOT="$test_root"
  ((budget > 0)) && AUDIT_DEADLINE=$(($(date +%s) + trace_budget))
  export -f trace_one select_one select_chunk reads build_dist_map
  export ROOT SELECTOR

  local k=0 s
  for s in "${suites[@]}"; do
    printf '%06d:%s\n' "$k" "$s"
    k=$((k + 1))
  done | xargs -d '\n' -P "$jobs" -I{} bash -c "trace_one \"\$1\" \"\$2\"" _ "$out" {}

  local f
  cat "$out"/reads/* 2>/dev/null | sort -u >"$out/files"
  mkdir -p "$out/chunks" || exit 2
  awk -v dir="$out/chunks" '{ printf "%06d:%s\n", NR - 1, $0 > (dir "/" sprintf("%05d", int((NR - 1) / 250))) }' "$out/files"
  find "$out/chunks" -type f | sort |
    xargs -d '\n' -r -P "$jobs" -I{} bash -c "select_chunk \"\$1\" \"\$2\"" _ "$out" {}

  local key
  cat "$out"/suites/* | sort >"$out/suites.tsv"
  for f in "$out"/suites/*; do
    key="${f##*/}"
    awk -v s="$(cut -f1 "$f")" '{ print s "\t" $0 }' "$out/reads/$key" 2>/dev/null
  done >"$out/edges.tsv"
  : >"$out/selected.tsv"
  : >"$out/verdicts.tsv"
  awk -v out="$out" '
    {
      base = out "/sel/" sprintf("%06d", NR - 1)
      selected = unchecked = unmapped = 0
      while ((getline line < (base ".out")) > 0) {
        selected++
        print $0 "\t" line >(out "/selected.tsv")
      }
      close(base ".out")
      reason = none = ""
      while ((getline line < (base ".err")) > 0) {
        if (line ~ /^not checked/) {
          unchecked = 1
          if (reason == "" && sub(/^not checked: /, "", line)) reason = line
        } else if (line ~ /^UNMAPPED:/) {
          unmapped = 1
        } else if (none == "" && line ~ /^(no-suite|deleted)/) {
          none = line
        }
      }
      close(base ".err")
      if (unchecked) verdict = "not checked: " reason
      else if (unmapped) verdict = "unmapped: CI runs its fallback corpus"
      else verdict = selected ? "selects " selected " other suite(s)" : none == "" ? "selects no suite" : none
      print $0 "\t" verdict >(out "/verdicts.tsv")
    }
  ' "$out/files"
  awk -F'\t' '
    function pkg_covered(suite, file,   i, o, t) {
      if (suite !~ /\.test\.(mjs|ts)$/) return 0
      for (i = 1; i <= pkg_n; i++) {
        o = pkg_own[i]
        if (index(suite, o) != 1) continue
        t = pkg_trg[i]
        if (substr(t, length(t)) == "/") {
          if (index(file, t) == 1) return 1
        } else if (file == t) {
          return 1
        }
      }
      return 0
    }
    FILENAME ~ /fallback$/ { fb[$0] = 1; next }
    FILENAME ~ /pkg-triggers$/ { pkg_n++; pkg_own[pkg_n] = $1; pkg_trg[pkg_n] = $2; next }
    FILENAME ~ /selected.tsv$/ { sel[$1 SUBSEP $2] = 1; next }
    FILENAME ~ /verdicts.tsv$/ { v[$1] = $2; next }
    v[$2] ~ /^(not checked|no-suite:)/ || (($2 SUBSEP $1) in sel) || pkg_covered($1, $2) { next }
    v[$2] ~ /^unmapped/ { if ($1 in fb) next; print $1 "\t" $2 "\tunmapped: the fallback corpus does not run this suite"; next }
    { print $1 "\t" $2 "\t" v[$2] }
  ' "$out/fallback" "$out/pkg-triggers" "$out/selected.tsv" "$out/verdicts.tsv" "$out/edges.tsv" | sort >"$out/gaps.tsv"

  local traced not_traced failed gaps gap_suites unchecked selector_errors
  read -r traced not_traced failed < <(awk -F'\t' '
    $2 == "not-traced" { n++; next }
    { t++; if ($2 != 0) f++ }
    END { print t + 0, n + 0, f + 0 }' "$out/suites.tsv")
  gaps=$(wc -l <"$out/gaps.tsv")
  gap_suites=$(cut -f1 "$out/gaps.tsv" | sort -u | wc -l)
  unchecked=$(grep -c $'\tnot checked' "$out/verdicts.tsv" || true)
  selector_errors=$(grep -c $'\tnot checked: selector exit ' "$out/verdicts.tsv" || true)
  {
    echo "## Test-selection trace audit"
    echo
    echo "Commit \`$(git rev-parse --short=9 HEAD)\`, shard $shard, ${#suites[@]} suite(s): $traced traced" \
      "($failed exited non-zero; their reads still count), $not_traced not traced (budget)."
    echo "$(wc -l <"$out/files") distinct tracked file(s) read; $unchecked not checked against the selector (budget spent or selector error)."
    echo
    if ((not_traced > 0)); then
      echo "**Not traced, so not checked** (the budget ran out before they started):"
      echo
      awk -F'\t' '$2 == "not-traced" { printf "- `%s`\n", $1 }' "$out/suites.tsv"
      echo
    fi
    if ((selector_errors > 0)); then
      echo "**Trace error**: $selector_errors file(s) could not be checked because \`$SELECTOR\` exited non-zero:"
      echo
      awk -F'\t' -v max="$SUMMARY_ROWS" '$2 ~ /^not checked: selector exit / && ++c <= max { printf "- `%s` (%s)\n", $1, $2 }' "$out/verdicts.tsv"
      echo
    fi
    if ((gaps == 0)); then
      echo "No gap: every file a traced suite read selects that suite."
    else
      echo "**$gaps gap(s) in $gap_suites suite(s)**: the suite read the file, and the selector" \
        "(\`$SELECTOR --explain\` on a one-file diff) does not select the suite for a change to it."
      echo
      echo "| suite | file it read | selector on that file |"
      echo "| --- | --- | --- |"
      awk -F'\t' -v max="$SUMMARY_ROWS" 'NR <= max { printf "| `%s` | `%s` | %s |\n", $1, $2, $3 }' "$out/gaps.tsv"
      ((gaps > SUMMARY_ROWS)) && echo && echo "First $SUMMARY_ROWS of $gaps rows; gaps.tsv in the artifact has all of them."
    fi
  } >"$out/report.md"
  publish "$out/report.md"
  echo "Artifacts: $out (report.md, gaps.tsv, suites.tsv, reads/, logs/)" >&2
  if ((strict != 0)); then
    ((gaps == 0 && not_traced + unchecked == 0)) && return 0
    return 1
  fi
  ((selector_errors > 0)) && return 2
  ((gaps > 0)) && return 1
  return 0
}

replay_rows() {
  local suite="$1" good="$2" bad="$3" wt="$4" c verdict rc fallback flag
  local -a files
  for c in $(git rev-list --first-parent --reverse "$good..$bad"); do
    mapfile -t files < <(git diff --name-only "$c^" "$c")
    git -C "$wt" checkout -q --detach "$c" || {
      printf '%s\terror: checkout failed\n' "$c"
      continue
    }
    rc=0
    flag="$(cd "$wt" && unmapped_flag)"
    (cd "$wt" && bash scripts/affected-tests.sh "$flag" -- "${files[@]}") \
      >"$wt.out" 2>"$wt.err" || rc=$?
    [[ "$rc" -eq 4 && "$flag" == --unmapped-corpus ]] && rc=0
    if grep -qxF -- "$suite" "$wt.out"; then
      verdict="selected"
    elif grep -q '^UNMAPPED:' "$wt.err" && [[ "$flag" == --unmapped-corpus ]]; then
      verdict="not selected (unmapped file: its language corpus does not run it)"
    elif grep -q '^UNMAPPED:' "$wt.err"; then
      if ! fallback="$(cd "$wt" && fallback_corpus)"; then
        verdict="error: cannot derive the unmapped fallback's suites"
      elif grep -qxF -- "$suite" <<<"$fallback"; then
        verdict="selected (unmapped file: the full-corpus fallback runs it)"
      else
        verdict="not selected (unmapped file: the full-corpus fallback does not run it)"
      fi
    elif ((rc != 0)); then
      verdict="error: selector exit $rc"
    else
      verdict="not selected"
    fi
    printf '%s\t%s\t%s\n' "$c" "$verdict" "$(git log -1 --format=%s "$c")"
  done
}

REPLAY_ROOT=""
replay_cleanup() {
  [[ -n "$REPLAY_ROOT" ]] || return 0
  [[ -e "$REPLAY_ROOT/wt" ]] && git worktree remove --force "$REPLAY_ROOT/wt" 2>/dev/null
  rm -rf "$REPLAY_ROOT"
  REPLAY_ROOT=""
}

replay_report() {
  local suite="$1" good="$2" bad="$3" report="$4" wt rows selected total errors
  REPLAY_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/selection-replay.XXXXXX")" || die "cannot create a replay directory"
  trap replay_cleanup EXIT
  wt="$REPLAY_ROOT/wt"
  git worktree add -q --detach "$wt" "$bad" || die "cannot add a worktree at $bad"
  rows="$(replay_rows "$suite" "$good" "$bad" "$wt")"
  replay_cleanup
  trap - EXIT
  total=$(printf '%s' "$rows" | grep -c . || true)
  selected=$(printf '%s\n' "$rows" | grep -c $'\tselected' || true)
  errors=$(printf '%s\n' "$rows" | grep -c $'\terror:' || true)
  {
    echo "### \`$suite\`"
    echo
    echo "Last green \`${good:0:9}\`, failed at \`${bad:0:9}\`: $total commit(s) in between."
    echo
    if ((total == 0)); then
      echo "No commit in the range; nothing to replay."
    elif ((selected == 0 && errors > 0)); then
      echo "**Inconclusive**: $errors of $total commit(s) could not be replayed and no other commit selected this suite; not counted as a selection miss."
    elif ((selected == 0)); then
      echo "**Selection miss**: no commit's pull-request selection included this suite."
    else
      echo "Selected by $selected of $total commit(s): a regression the pull-request run should have caught, or a flake."
    fi
    echo
    if ((total > 0)); then
      echo "| commit | selector verdict | subject |"
      echo "| --- | --- | --- |"
      printf '%s\n' "$rows" | awk -F'\t' '{ printf "| `%s` | %s | %s |\n", substr($1, 1, 9), $2, $3 }'
      echo
    fi
  } >>"$report"
  ((total == 0 || selected > 0 || errors > 0))
}

cmd_replay() {
  local suite="" good="" bad="" out=""
  while (($#)); do
    case "$1" in
      --suite) suite="${2:-}" && shift 2 ;;
      --good) good="${2:-}" && shift 2 ;;
      --bad) bad="${2:-}" && shift 2 ;;
      --out) out="${2:-}" && shift 2 ;;
      *) die "unknown replay option: $1" ;;
    esac
  done
  [[ -n "$suite" && -n "$good" && -n "$bad" ]] || die "replay needs --suite, --good and --bad"
  out="${out:-$(mktemp -d "${TMPDIR:-/tmp}/selection-audit.XXXXXX")}"
  mkdir -p "$out" || exit 2
  echo "## Red replay" >"$out/report.md"
  echo >>"$out/report.md"
  local rc=0
  replay_report "$suite" "$(git rev-parse "$good")" "$(git rev-parse "$bad")" "$out/report.md" || rc=1
  publish "$out/report.md"
  return "$rc"
}

declare -A RUN_JOBS=()
job_logs() {
  local repo="$1" run="$2" dir="$3" want="${4:-}" id conclusion listing="${RUN_JOBS[$2]:-}"
  if [[ -z "$listing" ]]; then
    listing="$(gh api --paginate "repos/$repo/actions/runs/$run/jobs?per_page=100" \
      --jq '.jobs[] | [.id, .conclusion] | @tsv')" && RUN_JOBS[$run]="$listing"
  fi
  while IFS=$'\t' read -r id conclusion; do
    [[ -n "$id" ]] || continue
    [[ -z "$want" || "$conclusion" == "$want" ]] || continue
    [[ -s "$dir/$run.$id.log" ]] ||
      gh run view "$run" -R "$repo" --job "$id" --log >"$dir/$run.$id.log" 2>/dev/null || true
  done <<<"$listing"
}

cmd_red_replay() {
  local run="" repo="${GITHUB_REPOSITORY:-}" out="" max_runs=30
  while (($#)); do
    case "$1" in
      --run-id) run="${2:-}" && shift 2 ;;
      --repo) repo="${2:-}" && shift 2 ;;
      --out) out="${2:-}" && shift 2 ;;
      *) die "unknown red-replay option: $1" ;;
    esac
  done
  [[ "$run" =~ ^[0-9]+$ && -n "$repo" ]] || die "red-replay needs --run-id and --repo (or GITHUB_REPOSITORY)"
  command -v gh >/dev/null || die "gh is required"
  out="${out:-$(mktemp -d "${TMPDIR:-/tmp}/selection-audit.XXXXXX")}"
  mkdir -p "$out/logs" || exit 2

  local bad workflow created
  IFS=$'\t' read -r bad workflow created < <(gh api "repos/$repo/actions/runs/$run" \
    --jq '[.head_sha, .workflow_id, .created_at] | @tsv') || die "cannot read run $run"
  job_logs "$repo" "$run" "$out/logs" failure
  local -a failing=()
  local s
  while IFS= read -r s; do
    git cat-file -e "$bad:$s" 2>/dev/null && failing+=("$s")
  done < <(cat "$out"/logs/"$run".*.log 2>/dev/null | tr -d '\r' |
    sed -nE 's/\x1b\[[0-9;]*m//g; s/^.*[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //;
      s/^FAIL: ([^ ]+).*/\1/p; s/^FAILED ([^: ]+)::.*/\1/p' |
    grep -E '(\.test\.sh|(^|/)test_[^/]*\.py)$' | sort -u)

  local report="$out/report.md" rc=0 suite green sha good
  {
    echo "## Red replay of pr-require-checks run [$run](https://github.com/$repo/actions/runs/$run)"
    echo
    echo "Failed at \`${bad:0:9}\`; ${#failing[@]} failing suite(s) found in the failed jobs' logs."
    echo
  } >"$report"
  if ((${#failing[@]} == 0)); then
    echo "No \`FAIL: <suite>\` line in a failed job: the red came from a gate, not a suite, so there is no selection to replay." >>"$report"
    publish "$report"
    return 0
  fi
  gh api "repos/$repo/actions/workflows/$workflow/runs?branch=main&status=success&created=%3C$created&per_page=$max_runs" \
    --jq '.workflow_runs[] | select(.event == "push" or .event == "schedule") | [.id, .head_sha] | @tsv' \
    >"$out/green-runs.tsv" || die "cannot list earlier runs"
  for suite in "${failing[@]}"; do
    good=""
    while IFS=$'\t' read -r green sha; do
      job_logs "$repo" "$green" "$out/logs"
      if grep -qF -- "$suite" "$out"/logs/"$green".*.log 2>/dev/null; then
        good="$sha"
        break
      fi
    done <"$out/green-runs.tsv"
    if [[ -z "$good" ]]; then
      printf '### %s\n\nNo green run among the last %s successful runs names this suite; not replayed.\n\n' \
        "\`$suite\`" "$max_runs" >>"$report"
      continue
    fi
    replay_report "$suite" "$good" "$bad" "$report" || rc=1
  done
  publish "$report"
  return "$rc"
}

case "${1:-}" in
  trace | changed | replay | red-replay)
    if ! ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || ! cd "$ROOT"; then
      die "not inside a git work tree"
    fi
    cmd="cmd_${1/-/_}"
    shift && "$cmd" "$@"
    ;;
  reads)
    [[ $# -eq 3 ]] || die "reads needs <strace-log> <root>"
    reads "$2" "$3"
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
