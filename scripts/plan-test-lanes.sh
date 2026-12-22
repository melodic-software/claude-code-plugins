#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
cd "$ROOT" || exit 2
# shellcheck source=lib/read-list.sh
. scripts/lib/read-list.sh || exit 2
# shellcheck source=lib/changed-files.sh
. scripts/lib/changed-files.sh || exit 2
# shellcheck source=lib/suite-corpus.sh
. scripts/lib/suite-corpus.sh || exit 2
# shellcheck source=lib/suite-toolchains.sh
. scripts/lib/suite-toolchains.sh || exit 2

SECONDS_LIST="scripts/suite-seconds.txt"
WINDOWS_LIST="scripts/test-windows-plan.txt"
WINDOWS_INERT="scripts/test-windows-inert-paths.txt"
PACKAGES_LIST="scripts/outside-node-packages.txt"
EXCLUSIONS_LIST="scripts/outside-node-exclusions.txt"
PYTHON_SERIAL_LIST="scripts/run-python-tests-serial.txt"
WRAPPERS_LIST="scripts/python-in-bash-wrappers.txt"
DEFAULT_SECONDS=5
SUBPROJECTS_LIST="scripts/node-subprojects.txt"

usage() {
  cat >&2 <<'EOF'
Plan the pr-require-checks.yml test lanes and pr-test-platforms.yml jobs from the change's suite selection.

  scripts/plan-test-lanes.sh                 the whole tree
  scripts/plan-test-lanes.sh --base <ref>    the change since the merge base with <ref>
  scripts/plan-test-lanes.sh -- <path>...    the change made of these paths
  --trace-legs <n>                           give the bash lane at least n partitions, one per selection-trace shard
  --skip-covered-python-wrappers             omit pure Python-in-Bash wrappers whose every target test_*.py is in Test Python

Prints key=value lines for $GITHUB_OUTPUT on stdout and a summary on stderr.
Exit: 0 planned; 2 usage, a failed selector or listing, or a selected suite no lane runs.
EOF
  exit 2
}
die() {
  echo "plan-test-lanes: $*" >&2
  exit 2
}

base=""
given=0
trace_legs=0
skip_covered_wrappers="${PLAN_SKIP_COVERED_PYTHON_WRAPPERS:-0}"
declare -a changed=()
while (($# > 0)); do
  case "$1" in
    --base)
      [[ $# -ge 2 && -n "$2" ]] || usage
      base="$2"
      shift 2
      ;;
    --trace-legs)
      [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || usage
      trace_legs=$((10#$2))
      shift 2
      ;;
    --skip-covered-python-wrappers)
      skip_covered_wrappers=1
      shift
      ;;
    --)
      shift
      given=1
      changed=("${@#./}")
      break
      ;;
    *) usage ;;
  esac
done
[[ -n "$base" && "$given" -eq 1 ]] && usage

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

whole_bash=0
whole_python=0
whole_node=0
whole_windows=0
python_pin=0
node_pin=0
coinstall=0
if [[ -n "$base" ]]; then
  changed_files::verify_base "$base" || die "base ref '$base' does not resolve to a commit"
  mb="$(git merge-base "$base" HEAD)" || die "'$base' and HEAD have no merge base"
  changed_files::into changed "$mb" --include-deleted || die "listing the files changed since $mb failed"
  git ls-files --others --exclude-standard >"$WORK/untracked" || die "listing the untracked files failed"
  mapfile -t -O "${#changed[@]}" changed <"$WORK/untracked"
elif [[ "$given" -eq 0 ]]; then
  whole_bash=1
  whole_python=1
  whole_node=1
  whole_windows=1
fi
for f in ${changed[@]+"${changed[@]}"}; do
  case "$f" in
    .github/capabilities/pr-checks/*.test.ts | .github/capabilities/pr-checks/fixtures/*) ;;
    .github/workflows/pr-require-checks.yml | .github/actions/pr-require-checks/select-tests/action.yml | .github/capabilities/pr-checks/plan-test-lanes.ts)
      whole_bash=1
      whole_python=1
      whole_node=1
      ;;
    .github/actions/pr-require-checks/test-bash/action.yml | .github/capabilities/pr-checks/run-bash-partition.ts | .github/capabilities/pr-checks/run-bash-leg.ts)
      whole_bash=1
      ;;
    .github/actions/pr-require-checks/test-python/action.yml)
      whole_python=1
      ;;
    .github/actions/pr-require-checks/test-node/action.yml | .github/capabilities/pr-checks/run-outside-node-packages.ts)
      whole_node=1
      ;;
    .github/capabilities/pr-checks/install-partition-toolchains.ts | .github/capabilities/pr-checks/install-leg-toolchains.ts | .github/capabilities/pr-checks/resolve-partition-flags.ts | .github/capabilities/pr-checks/resolve-leg-flags.ts)
      whole_bash=1
      whole_python=1
      ;;
    .github/workflows/pr-test-platforms.yml | .github/actions/run-platform-lane/* | "$WINDOWS_INERT") whole_windows=1 ;;
    .python-version)
      python_pin=1
      whole_windows=1
      ;;
    pyproject.toml | uv.lock | requirements*.txt | .github/requirements-ci*.txt | plugins/animation/requirements.txt | plugins/playwright/skills/demo-video/requirements.txt | lib/media-render/requirements.txt) python_pin=1 ;;
    .node-version | package.json | package-lock.json) node_pin=1 ;;
    *) ;;
  esac
  case "$f" in
    .github/requirements-ci.txt | plugins/animation/requirements.txt | plugins/playwright/skills/demo-video/requirements.txt | lib/media-render/requirements.txt) coinstall=1 ;;
    *) ;;
  esac
done

select_into() {
  local out="$1" n parts size i
  local -a pids=() rcs=()
  shift
  n=$#
  parts=$(((n + 99) / 100))
  ((parts <= CPUS)) || parts=$CPUS
  size=$(((n + parts - 1) / parts))
  for ((i = 0; i * size < n; i++)); do
    bash scripts/affected-tests.sh --unmapped-corpus -- "${@:i*size+1:size}" >"$out.$i" 2>"$WORK/selector.$i.err" &
    pids+=($!)
  done
  for i in "${!pids[@]}"; do
    rcs[i]=0
    wait "${pids[i]}" || rcs[i]=$?
  done
  for i in "${!pids[@]}"; do
    case "${rcs[i]}" in
      0) ;;
      4)
        unmapped=$((unmapped + $(awk '/^UNMAPPED:/ { n = $2; exit } END { print n + 0 }' "$WORK/selector.$i.err")))
        awk '/^UNMAPPED:/ { f = 1; print; next } f && /^  - / { print; next } { f = 0 }' "$WORK/selector.$i.err" >&2
        ;;
      *)
        cat "$WORK/selector.$i.err" >&2
        die "scripts/affected-tests.sh exited ${rcs[i]}; the selection is unknown"
        ;;
    esac
  done
  LC_ALL=C sort -u "$out".* >"$out" || die "merging the selector runs failed"
}
CPUS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 1)"
[[ "$CPUS" =~ ^[1-9][0-9]*$ ]] || CPUS=1

inert=() win_changed=() inert_changed=()
read_list::into inert "$WINDOWS_INERT" --comments inline || exit 2
for f in ${changed[@]+"${changed[@]}"}; do
  for pat in ${inert[@]+"${inert[@]}"}; do
    # shellcheck disable=SC2053 # the right-hand side is a glob on purpose.
    [[ "$f" == $pat ]] && {
      inert_changed+=("$f")
      continue 2
    }
  done
  win_changed+=("$f")
done
unmapped=0
: >"$WORK/win-selection"
: >"$WORK/inert-selection"
all_whole=$((whole_bash && whole_python && whole_node))
if [[ ${#changed[@]} -gt 0 ]] && ((! all_whole || ! whole_windows)); then
  [[ ${#win_changed[@]} -eq 0 ]] || select_into "$WORK/win-selection" "${win_changed[@]}"
  [[ ${#inert_changed[@]} -eq 0 ]] || select_into "$WORK/inert-selection" "${inert_changed[@]}"
fi
cat "$WORK/win-selection" "$WORK/inert-selection" >"$WORK/selection"
WIN_SELECTION="$WORK/win-selection"

exclusions=() outside=() subprojects=() rows=()
read_list::into exclusions "$EXCLUSIONS_LIST" --comments inline || exit 2
read_list::into outside "$PACKAGES_LIST" --comments inline || exit 2
read_list::into subprojects "$SUBPROJECTS_LIST" --comments inline || exit 2

declare -A OUTSIDE_TRIGGERS=(
  [".github/actions/log-api-budget"]=".github/workflows/"
  [".github/scripts/lib"]=".github/workflows/"
  [".github/scripts/pr-merge"]=".github/workflows/"
  [".github/scripts/pr-require-checks"]=".github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/*/action.yml .github/capabilities/pr-checks/ .github/scripts/pr-unblock/dependency-classify.mjs .github/scripts/lib/"
  [".github/scripts/upstream-apply-changelog"]=".github/workflows/upstream-apply-changelog.yml .github/workflows/_upstream-apply-changelog-select.yml .github/workflows/_upstream-apply-changelog-leg.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/_upstream-apply-changelog-native.yml .github/workflows/_upstream-apply-changelog-scan.yml .github/actions/run-upstream-write/action.yml .github/scripts/lib/"
  [".github/scripts/plugin-eval"]=".github/workflows/pr-run-plugin-evals.yml .github/workflows/pr-run-plugin-evals-leg.yml .github/workflows/_measure-skill-edit-pass.yml .github/workflows/_measure-skill-edit-propose.yml .github/workflows/_measure-skill-edit-scan.yml .github/workflows/_measure-skill-edit-compare.yml .github/workflows/measure-skill-edit.yml .github/scripts/lib/"
  ["scripts/lane-transcripts"]=".github/workflows/"
)

((${#subprojects[@]})) || die "$SUBPROJECTS_LIST has no rows"
packages=""
for row in "${subprojects[@]}"; do
  read -r pkg owner _ <<<"$row"
  [[ -n "$owner" ]] || die "$SUBPROJECTS_LIST row '$pkg' has no owner directory"
  packages+="${packages:+$'\n'}$row"
done
for p in "${outside[@]}"; do packages+=$'\n'"$p $p/${OUTSIDE_TRIGGERS[$p]:+ ${OUTSIDE_TRIGGERS[$p]}}"; done

owner_package() {
  local pkg owner rest
  while read -r pkg owner rest; do
    [[ "$1" == "$owner"* ]] && {
      printf '%s\n' "$pkg"
      return 0
    }
  done <<<"$packages"
  return 1
}

normpath() {
  local -a out=() parts=()
  local part
  IFS=/ read -r -a parts <<<"$1"
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) ;;
      ..) [[ ${#out[@]} -gt 0 ]] && unset 'out[${#out[@]}-1]' ;;
      *) out+=("$part") ;;
    esac
  done
  (IFS=/ && printf '%s\n' "${out[*]}")
}

declare -A BASH_SET=() PY_SET=() PKG_SET=()
while IFS= read -r s; do
  [[ -n "$s" ]] || continue
  case "$s" in
    *.test.sh) BASH_SET["$s"]=1 ;;
    *.Tests.ps1) ;;
    *.test.js | *.test.mjs | *.test.cjs | *.test.ts)
      wrapper="${s%.test.*}.test.sh"
      if [[ -f "$wrapper" ]]; then
        BASH_SET["$wrapper"]=1
        continue
      fi
      for e in ${exclusions[@]+"${exclusions[@]}"}; do
        [[ "$s" == "$e"* ]] && continue 2
      done
      if pkg="$(owner_package "$s")"; then
        PKG_SET["$pkg"]=1
      elif [[ "$s" == plugins/*/hooks/*.test.ts || "$s" == */evals/fixtures/* ]]; then
        :
      else
        die "$s is a selected Node suite that no lane runs: it has no sibling .test.sh and no Node package in the test-node lane holds it"
      fi
      ;;
    *)
      [[ "${s##*/}" == test_*.py ]] || die "the selector returned '$s', which is no suite kind this planner knows"
      [[ "$s" == */evals/fixtures/* ]] || PY_SET["$s"]=1
      ;;
  esac
done <"$WORK/selection"

python_corpus() {
  git ls-files --cached --others --exclude-standard |
    awk '{ b = $0; sub(/.*\//, "", b) } b ~ /^test_.*\.py$/ && !/\/evals\/fixtures\//' ||
    die "listing the Python suites failed"
}

if ((whole_bash)); then
  suite_corpus::shell >"$WORK/bash" || die "listing the shell corpus failed"
  [[ -s "$WORK/bash" ]] || die "the shell corpus is empty: git lists no *.test.sh file"
else
  printf '%s\n' ${BASH_SET[@]+"${!BASH_SET[@]}"} | LC_ALL=C sort -u | grep . >"$WORK/bash"
fi

if ((whole_python || python_pin)); then
  python_corpus >"$WORK/python"
else
  printf '%s\n' ${PY_SET[@]+"${!PY_SET[@]}"} | LC_ALL=C sort -u | grep . >"$WORK/python"
fi

bash_skipped_wrappers="[]"
bash_hybrid_skip_py="[]"
if [[ "$skip_covered_wrappers" == "1" && -s "$WORK/bash" && -s "$WORK/python" && -f "$WRAPPERS_LIST" ]]; then
  declare -A PY_SELECTED=()
  while IFS= read -r pyf; do
    [[ -n "$pyf" ]] && PY_SELECTED["$pyf"]=1
  done <"$WORK/python"

  python_corpus >"$WORK/py-corpus"
  declare -a PY_ALL=()
  mapfile -t PY_ALL <"$WORK/py-corpus"

  declare -A BASH_SKIP_PURE=()
  declare -a SKIPPED_PURE_ARR=()
  declare -a SKIPPED_HYBRID_ARR=()
  wrapper_rows=()
  read_list::into wrapper_rows "$WRAPPERS_LIST" --comments inline || exit 2
  for wrow in ${wrapper_rows[@]+"${wrapper_rows[@]}"}; do
    read -r wmode wpath wtargets_str <<<"$wrow"
    [[ -n "$wmode" && -n "$wpath" && -n "$wtargets_str" ]] || continue
    grep -qxF "$wpath" "$WORK/bash" || continue
    read -r -a wpatterns <<<"$wtargets_str"
    matched_any=0
    all_covered=1
    for wp in "${wpatterns[@]}"; do
      if [[ "$wp" == *[\*\?\[]* ]]; then
        pat_matched=0
        for pyf in "${PY_ALL[@]}"; do
          # shellcheck disable=SC2053 # glob match on purpose
          if [[ "$pyf" == $wp ]]; then
            pat_matched=1
            matched_any=1
            if [[ -z "${PY_SELECTED[$pyf]+x}" ]]; then
              all_covered=0
              break 2
            fi
          fi
        done
        if ((! pat_matched)); then
          all_covered=0
          break
        fi
      else
        if [[ -f "$wp" ]]; then
          matched_any=1
          if [[ -z "${PY_SELECTED[$wp]+x}" ]]; then
            all_covered=0
            break
          fi
        else
          all_covered=0
          break
        fi
      fi
    done
    if ((matched_any && all_covered)); then
      if [[ "$wmode" == "pure" ]]; then
        BASH_SKIP_PURE["$wpath"]=1
        SKIPPED_PURE_ARR+=("$wpath")
      elif [[ "$wmode" == "hybrid" ]]; then
        SKIPPED_HYBRID_ARR+=("$wpath")
      fi
    fi
  done

  if ((${#SKIPPED_PURE_ARR[@]} > 0)); then
    : >"$WORK/bash.filtered"
    while IFS= read -r bs; do
      [[ -z "$bs" || -n "${BASH_SKIP_PURE[$bs]+x}" ]] || printf '%s\n' "$bs" >>"$WORK/bash.filtered"
    done <"$WORK/bash"
    mv "$WORK/bash.filtered" "$WORK/bash"
    bash_skipped_wrappers="$(printf '%s\n' "${SKIPPED_PURE_ARR[@]}" | LC_ALL=C sort -u | jq -Rnc '[inputs]')"
  fi
  if ((${#SKIPPED_HYBRID_ARR[@]} > 0)); then
    printf '%s\n' "${SKIPPED_HYBRID_ARR[@]}" | LC_ALL=C sort -u >"$WORK/hybrid-skip-py"
    bash_hybrid_skip_py="$(jq -Rnc '[inputs]' <"$WORK/hybrid-skip-py")"
  fi
fi

node_packages=""
while read -r pkg owner trigger; do
  [[ -n "$pkg" ]] || continue
  run=$((whole_node || node_pin))
  [[ -n "${PKG_SET[$pkg]+x}" ]] && run=1
  if ((! run)) && [[ ${#changed[@]} -gt 0 ]]; then
    triggers=("$pkg/")
    read -ra extra <<<"$trigger"
    triggers+=(${extra[@]+"${extra[@]}"})
    if [[ -f "$pkg/package.json" ]]; then
      while IFS= read -r dep; do
        [[ -n "$dep" ]] && triggers+=("$(normpath "$pkg/$dep")/")
      done < <(jq -r '[.dependencies, .devDependencies] | map(. // {}) | add | to_entries[]
          | select(.value | startswith("file:")) | .value | ltrimstr("file:")' "$pkg/package.json" | tr -d '\r')
    fi
    for f in "${changed[@]}"; do
      for t in "${triggers[@]}"; do
        if [[ "$t" == */ && "$f" == "$t"* ]] || [[ "$f" == "$t" ]]; then
          run=1
          break 2
        fi
      done
    done
  fi
  ((run)) && node_packages+="${node_packages:+ }$pkg"
done <<<"$packages"

pack() {
  local lane="$1" budget="$2" cap="$3" force="$4" workers="$5" list="$6" serial="${7:-/dev/null}" least="${8:-0}" hybrid_skip="${9:-/dev/null}"
  local runner
  case "$lane" in
    python) runner='(^|/)test_[^/]*[.]py$' ;;
    node) runner='(^|/)[^/.]+$' ;;
    *) runner='[.]test[.]sh$' ;;
  esac
  [[ -f "$serial" ]] || serial=/dev/null
  [[ -f "$hybrid_skip" ]] || hybrid_skip=/dev/null
  suite_toolchains::map_stream <"$list" |
    awk -v def="$DEFAULT_SECONDS" -v workers="$workers" -v runner="$runner" -v lane="$lane" '
      function domain_of(p, tc,   parts, dom) {
        if (tc ~ /(^| )browser( |$)/) return "planning-browser"
        if (tc ~ /(^| )(animation|demovideo|mediarender)( |$)/) return "media-and-video"
        if (tc ~ /(^| )lefthook( |$)/) return "hooks-and-formatters"
        if (tc ~ /(^| )(inventory|duckdb)( |$)/) return "harness-ops"
        if (tc ~ /(^| )visualcheck( |$)/) return "testing-visual"
        if (p ~ /^plugins\/[^\/]+\//) {
          split(p, parts, "/")
          dom = parts[2]
          if (dom ~ /-format$/ || dom == "actionlint" || dom == "spelling" || dom == "eol-normalizer" || dom == "testing-hooks") return "hooks-and-formatters"
          if (dom == "pixel-art" || dom == "retro-audio" || dom == "explainer-video" || dom == "animation" || dom == "speech") return "media-and-video"
          return dom
        }
        if (p ~ /^plugins\/[^\/]+$/) {
          split(p, parts, "/")
          return parts[2]
        }
        if (p ~ /^scripts\/lane-transcripts/) return "ci-automation"
        if (p ~ /^scripts\//) return "repo-scripts"
        if (p ~ /^\.github\//) return "ci-automation"
        if (p ~ /^lib\//) return "shared-lib"
        return "repo-core"
      }
      function tc_family_of(tc) {
        if (tc == "") return "base"
        if (tc ~ /(^| )browser( |$)/) return "planning-browser"
        if (tc ~ /(^| )(animation|demovideo|mediarender)( |$)/) return "media-and-video"
        if (tc ~ /(^| )lefthook( |$)/) return "hooks-and-formatters"
        if (tc ~ /(^| )(inventory|duckdb)( |$)/) return "harness-ops"
        if (tc ~ /(^| )visualcheck( |$)/) return "testing-visual"
        return "extra"
      }
      FILENAME == ARGV[1] {
        if ($0 ~ /^[[:blank:]]*(#|$)/) next
        secs[$1] = $2
        if ($1 ~ runner) { n++; sum += $2 }
        next
      }
      FILENAME == ARGV[2] { sub(/#.*/, ""); if (NF) alone[$1] = 1; next }
      FILENAME == ARGV[3] { if (NF) hskip[$1] = 1; next }
      NF {
        if (u == "") { u = n ? int(sum / n + 0.5) : 0; if (u < def) u = def }
        p = $1
        s = (p in hskip) ? 1 : ((p in secs) ? secs[p] : u)
        is_serial = (p in alone) ? 1 : 0
        idx = index($0, "\t")
        tc = idx ? substr($0, idx + 1) : ""
        fam = tc_family_of(tc)
        dom = domain_of(p, tc)
        printf "%s\t%s\t%s\t%s\t%s\t%s\n", s * (is_serial ? workers : 1), s, is_serial, p, tc, fam "\t" dom
      }' \
      "$SECONDS_LIST" "$serial" "$hybrid_skip" - |
    LC_ALL=C sort -t "$(printf '\t')" -k1,1nr -k4,4 |
    awk -F '\t' -v lane="$lane" -v budget="$budget" -v cap="$cap" -v force="$force" -v workers="$workers" -v coinstall="$coinstall" -v least="$least" -v tc_order="$SUITE_TOOLCHAIN_ORDER" '
      function part_makespan(l,   k, mx, t, tc_cnt) {
        mx = 0
        for (k = 0; k < workers; k++) if (wk[l, k] > mx) mx = wk[l, k]
        tc_cnt = 0
        for (k = 1; k <= nt; k++) if ((l, toolchain[k]) in has) tc_cnt++
        return serial_sec[l] + mx + tc_cnt * 5
      }
      function sim_add_makespan(l, i,   k, best_w, mx, tc_cnt, w, kw, added_tc, old_w) {
        tc_cnt = 0
        for (k = 1; k <= nt; k++) if ((l, toolchain[k]) in has) tc_cnt++
        added_tc = 0
        split(tcs[i], w, " ")
        for (kw in w) if (w[kw] != "" && !((l, w[kw]) in has)) added_tc++
        if (is_serial[i]) {
          mx = 0
          for (k = 0; k < workers; k++) if (wk[l, k] > mx) mx = wk[l, k]
          return serial_sec[l] + raw_sec[i] + mx + (tc_cnt + added_tc) * 5
        }
        best_w = 0
        for (k = 1; k < workers; k++) if (wk[l, k] < wk[l, best_w]) best_w = k
        mx = wk[l, best_w] + raw_sec[i]
        for (k = 0; k < workers; k++) {
          old_w = (k == best_w) ? (wk[l, k] + raw_sec[i]) : wk[l, k]
          if (old_w > mx) mx = old_w
        }
        return serial_sec[l] + mx + (tc_cnt + added_tc) * 5
      }
      function place_suite(l, i,   k, best_w, w, kw) {
        part_of[i] = l
        load[l] += work[i]
        cnt[l]++
        items[l] = items[l] (cnt[l] > 1 ? "," : "") "\"" path[i] "\""
        dom_work[l, dom[i]] += work[i]
        if (!((l, dom[i]) in dom_seen)) {
          dom_seen[l, dom[i]] = 1
          dom_cnt[l]++
          dom_list[l, dom_cnt[l]] = dom[i]
        }
        if (fam[i] != "base") part_has_opt[l] = 1
        if (is_serial[i]) {
          serial_sec[l] += raw_sec[i]
        } else {
          best_w = 0
          for (k = 1; k < workers; k++) if (wk[l, k] < wk[l, best_w]) best_w = k
          wk[l, best_w] += raw_sec[i]
        }
        split(tcs[i], w, " ")
        for (kw in w) if (w[kw] != "") has[l, w[kw]] = 1
      }
      function place_in_range(lo, hi, i,   l, best, best_m, m) {
        best = lo
        best_m = sim_add_makespan(lo, i)
        for (l = lo + 1; l <= hi; l++) {
          m = sim_add_makespan(l, i)
          if (m < best_m || (m == best_m && load[l] < load[best])) {
            best = l
            best_m = m
          }
        }
        place_suite(best, i)
      }
      function assign(L,   i, l, k, f, fidx, nf_opt, has_base, base_work, opt_work, rem, best_f, best_ratio, ratio, cur, base_lo, base_hi, base_P, opt_lo, opt_hi, opt_P, d, num_dom, d_idx, di, dj, tmp, thresh, target_l, best_m, m, has_media) {
        delete load; delete cnt; delete items; delete has; delete part_of
        delete serial_sec; delete wk; delete dom_work; delete dom_seen; delete dom_cnt; delete dom_list
        delete part_has_opt; delete fam_parts; delete fam_lo; delete fam_hi
        for (l = 0; l < L; l++) {
          load[l] = 0; cnt[l] = 0; serial_sec[l] = 0; dom_cnt[l] = 0; part_has_opt[l] = 0
          for (k = 0; k < workers; k++) wk[l, k] = 0
        }
        if (L == 1) {
          for (i = 1; i <= n; i++) place_suite(0, i)
        } else {
          nf_opt = 0; has_base = 0; base_work = 0; opt_work = 0; opt_cnt = 0
          for (fidx = 1; fidx <= nfam; fidx++) {
            f = fam_names[fidx]
            if (f == "base") { has_base = 1; base_work = fam_work[f] }
            else { nf_opt++; opt_work += fam_work[f]; opt_cnt += fam_cnt[f] }
          }
          if (has_base && nf_opt > 0) {
            opt_P = 1
            base_P = L - 1
            while (opt_P < opt_cnt && base_P > 1 && (opt_work / opt_P) > 0.85 * (base_work / base_P)) {
              opt_P++
              base_P--
            }
            if (base_P > fam_cnt["base"]) {
              opt_P += base_P - fam_cnt["base"]
              base_P = fam_cnt["base"]
            }
          } else if (has_base) {
            opt_P = 0; base_P = L
          } else {
            opt_P = L; base_P = 0
          }
          opt_lo = 0; opt_hi = opt_P - 1
          base_lo = opt_P; base_hi = L - 1
          if (opt_P > 0) {
            if (nf_opt <= opt_P) {
              for (fidx = 1; fidx <= nfam; fidx++) {
                f = fam_names[fidx]
                if (f != "base") fam_parts[f] = 1
              }
              rem = opt_P - nf_opt
              while (rem > 0) {
                best_f = ""; best_ratio = -1
                for (fidx = 1; fidx <= nfam; fidx++) {
                  f = fam_names[fidx]
                  if (f == "base" || fam_parts[f] >= fam_cnt[f]) continue
                  ratio = fam_work[f] / fam_parts[f]
                  if (ratio > best_ratio) { best_ratio = ratio; best_f = f }
                }
                if (best_f == "") break
                fam_parts[best_f]++
                rem--
              }
              cur = opt_lo
              for (fidx = 1; fidx <= nfam; fidx++) {
                f = fam_names[fidx]
                if (f == "base") continue
                fam_lo[f] = cur
                fam_hi[f] = cur + fam_parts[f] - 1
                cur += fam_parts[f]
              }
              for (i = 1; i <= n; i++) {
                if (fam[i] != "base") place_in_range(fam_lo[fam[i]], fam_hi[fam[i]], i)
              }
            } else {
              delete of_order; k = 0
              for (fidx = 1; fidx <= nfam; fidx++) {
                f = fam_names[fidx]
                if (f != "base") of_order[++k] = f
              }
              for (di = 1; di <= k; di++) {
                for (dj = di + 1; dj <= k; dj++) {
                  if (fam_work[of_order[dj]] > fam_work[of_order[di]] || (fam_work[of_order[dj]] == fam_work[of_order[di]] && of_order[dj] < of_order[di])) {
                    tmp = of_order[di]; of_order[di] = of_order[dj]; of_order[dj] = tmp
                  }
                }
              }
              cur = opt_lo
              for (di = 1; di <= k; di++) {
                f = of_order[di]
                if (opt_P > 1 && di == 1 && fam_work[f] > 1.2 * (opt_work / opt_P) && opt_P >= 3) {
                  sub_p = int((opt_P * fam_work[f]) / opt_work + 0.5)
                  if (sub_p < 2) sub_p = 2
                  if (sub_p >= opt_P) sub_p = opt_P - 1
                  for (i = 1; i <= n; i++) if (fam[i] == f) place_in_range(opt_lo, opt_lo + sub_p - 1, i)
                  cur = opt_lo + sub_p
                } else {
                  target_l = cur
                  best_m = part_makespan(cur)
                  for (l = cur + 1; l <= opt_hi; l++) {
                    m = part_makespan(l)
                    if (m < best_m || (m == best_m && load[l] < load[target_l])) { target_l = l; best_m = m }
                  }
                  for (i = 1; i <= n; i++) if (fam[i] == f) place_suite(target_l, i)
                }
              }
            }
          }
          # Place pure-base suites with domain affinity across [base_lo..base_hi].
          if (base_P > 0) {
            if (base_P == 1) {
              for (i = 1; i <= n; i++) if (fam[i] == "base") place_suite(base_lo, i)
            } else {
              delete bd_order; num_dom = 0
              for (d in base_dom_work) bd_order[++num_dom] = d
              for (di = 1; di <= num_dom; di++) {
                for (dj = di + 1; dj <= num_dom; dj++) {
                  if (base_dom_work[bd_order[dj]] > base_dom_work[bd_order[di]] || (base_dom_work[bd_order[dj]] == base_dom_work[bd_order[di]] && bd_order[dj] < bd_order[di])) {
                    tmp = bd_order[di]; bd_order[di] = bd_order[dj]; bd_order[dj] = tmp
                  }
                }
              }
              thresh = 1.15 * (base_work / base_P)
              for (d_idx = 1; d_idx <= num_dom; d_idx++) {
                d = bd_order[d_idx]
                if (base_dom_work[d] <= thresh) {
                  target_l = base_lo
                  best_load = load[base_lo]
                  for (l = base_lo + 1; l <= base_hi; l++) {
                    if (load[l] < best_load || (load[l] == best_load && part_makespan(l) < part_makespan(target_l))) {
                      target_l = l
                      best_load = load[l]
                    }
                  }
                  for (i = 1; i <= n; i++) if (fam[i] == "base" && dom[i] == d) place_suite(target_l, i)
                }
              }
              for (d_idx = 1; d_idx <= num_dom; d_idx++) {
                d = bd_order[d_idx]
                if (base_dom_work[d] > thresh) {
                  for (i = 1; i <= n; i++) if (fam[i] == "base" && dom[i] == d) place_in_range(base_lo, base_hi, i)
                }
              }
            }
          }
        }
        if (coinstall && lane == "bash") {
          has_media = -1
          for (l = 0; l < L; l++) if ((l, "media-and-video") in dom_seen) { has_media = l; break }
          if (has_media < 0) has_media = 0
          has[has_media, "animation"] = 1
          has[has_media, "demovideo"] = 1
          has[has_media, "mediarender"] = 1
        }
        return L
      }
      function critical(L,   l, t, worst) {
        worst = 0
        for (l = 0; l < L; l++) {
          t = part_makespan(l)
          if (t > worst) worst = t
        }
        return worst
      }
      function sanitize_slug(s) {
        s = tolower(s)
        gsub(/[^a-z0-9-]+/, "-", s)
        gsub(/-+/, "-", s)
        sub(/^-+/, "", s)
        sub(/-+$/, "", s)
        if (s == "" || s ~ /^[0-9]/) s = "part-" s
        if (length(s) > 28) {
          s = substr(s, 1, 28)
          sub(/-+$/, "", s)
        }
        return s
      }
      function slug_for(l,   k, d, d1, d2, w1, w2, base_s, cand, suf) {
        if (cnt[l] == 0) {
          trace_idx++
          return "trace-" trace_idx
        }
        d1 = ""; d2 = ""; w1 = -1; w2 = -1
        for (k = 1; k <= dom_cnt[l]; k++) {
          d = dom_list[l, k]
          if (dom_work[l, d] > w1 || (dom_work[l, d] == w1 && d < d1)) {
            w2 = w1; d2 = d1; w1 = dom_work[l, d]; d1 = d
          } else if (dom_work[l, d] > w2 || (dom_work[l, d] == w2 && d < d2)) {
            w2 = dom_work[l, d]; d2 = d
          }
        }
        if (dom_cnt[l] == 1) {
          base_s = d1
        } else if (part_has_opt[l] && ((d1 == "media-and-video" && d2 == "harness-ops") || (d1 == "harness-ops" && d2 == "media-and-video"))) {
          base_s = "media-and-harness"
        } else if (dom_cnt[l] == 2 && length(d1 "-" d2) <= 28) {
          base_s = d1 "-" d2
        } else {
          base_s = d1
        }
        base_s = sanitize_slug(base_s)
        cand = base_s
        suf = 2
        while (cand in used_slug) {
          cand = base_s "-" suf
          suf++
        }
        used_slug[cand] = 1
        return cand
      }
      {
        if ($4 ~ /["\\]/) { print "plan-test-lanes: a suite path carries a quote or a backslash: " $4 > "/dev/stderr"; bad = 1; exit }
        n++
        work[n] = $1 + 0
        raw_sec[n] = $2 + 0
        is_serial[n] = $3 + 0
        path[n] = $4
        tcs[n] = $5
        fam[n] = $6
        dom[n] = $7
        total += work[n]
        if (!(fam[n] in fam_work)) fam_names[++nfam] = fam[n]
        fam_work[fam[n]] += work[n]
        fam_cnt[fam[n]]++
        if (fam[n] == "base") base_dom_work[dom[n]] += work[n]
      }
      END {
        if (bad) exit 2
        if (n == 0 && least < 1) {
          printf "%s=false\n%s_partitions=[\"none\"]\n%s_plan={}\n%s_needs={}\n", lane, lane, lane, lane
          printf "%s: nothing selected\n", lane > "/dev/stderr"
          exit 0
        }
        nt = split(tc_order, toolchain, " ")
        parts = 0
        if (n) {
          parts = int((total + budget - 1) / budget)
          if (force || parts > cap) parts = cap
          if (parts > n) parts = n
          if (parts < 1) parts = 1
          assign(parts); limit = critical(parts)
          for (l = 1; l < parts; l++) if (critical(assign(l)) <= limit) { parts = l; break }
          assign(parts)
        }
        if (parts < least) parts = least
        partsj = ""; planj = ""; needsj = ""; loads = ""
        delete used_slug; trace_idx = 0
        for (l = 0; l < parts; l++) {
          slug = slug_for(l)
          s = ""
          for (k = 1; k <= nt; k++) if ((l, toolchain[k]) in has) s = s " " toolchain[k]
          sub(/^ /, "", s)
          partsj = partsj (l ? "," : "") "\"" slug "\""
          planj = planj (l ? "," : "") "\"" slug "\":[" items[l] "]"
          needsj = needsj (l ? "," : "") "\"" slug "\":\"" s "\""
          loads = loads (l ? " " : "") slug "=" (load[l] + 0) "s/" (cnt[l] + 0)
        }
        printf "%s=true\n%s_partitions=[%s]\n%s_plan={%s}\n%s_needs={%s}\n", lane, lane, partsj, lane, planj, lane, needsj
        printf "%s: %d suite(s), %d suite-seconds, %d partition(s): %s\n", lane, n, total, parts, loads > "/dev/stderr"
      }' || die "planning the $lane partitions failed"
}

pack bash 120 12 "$whole_bash" 3 "$WORK/bash" scripts/run-plugin-tests-serial.txt "$trace_legs" "$WORK/hybrid-skip-py"
echo "bash_skipped_wrappers=$bash_skipped_wrappers"
echo "bash_hybrid_skip_py=$bash_hybrid_skip_py"
pack python 180 6 0 3 "$WORK/python" "$PYTHON_SERIAL_LIST"
tr ' ' '\n' <<<"$node_packages" | grep . >"$WORK/node"
pack node 140 8 0 1 "$WORK/node"
echo "node_packages=$node_packages"

read_list::into rows "$WINDOWS_LIST" --comments inline || exit 2
declare -A KEY_ON=() JOB_ON=()
declare -a keys=() jobs=()
for row in "${rows[@]}"; do
  read -r job key pats <<<"$row"
  [[ -n "$key" ]] || die "$WINDOWS_LIST: '$row' names a job and no step key"
  read -r -a patterns <<<"${pats:-$key}"
  [[ -n "${JOB_ON[$job]+x}" ]] || {
    JOB_ON["$job"]=0
    jobs+=("$job")
  }
  [[ -n "${KEY_ON[$key]+x}" ]] || {
    KEY_ON["$key"]=0
    keys+=("$key")
  }
  on="$whole_windows"
  if ((! on)); then
    for pat in "${patterns[@]}"; do
      while IFS= read -r s; do
        # shellcheck disable=SC2053 # the right-hand side is a glob on purpose.
        [[ -n "$s" && "$s" == $pat ]] && {
          on=1
          break 2
        }
      done <"$WIN_SELECTION"
    done
  fi
  if ((on)); then
    KEY_ON["$key"]=1
    JOB_ON["$job"]=1
  fi
done
json_on() {
  local -n _set="$1"
  shift
  local json="" x
  for x in "$@"; do
    [[ "${_set[$x]}" == 1 ]] && json+="${json:+,}\"$x\""
  done
  printf '[%s]' "$json"
}
echo "windows_jobs=$(json_on JOB_ON "${jobs[@]}")"
win_only=()
for j in "${jobs[@]}"; do
  [[ "$j" == test-windows-* ]] && win_only+=("$j")
done
win_lanes="$(json_on JOB_ON "${win_only[@]}")"
echo "windows_lanes=$win_lanes"
if [[ "$win_lanes" != "[]" ]]; then
  echo "run_windows=true"
else
  echo "run_windows=false"
fi
if [[ "${JOB_ON['test-macos-planning-shared']:-0}" == 1 ]]; then
  echo "run_macos=true"
else
  echo "run_macos=false"
fi
echo "windows_steps=$(json_on KEY_ON "${keys[@]}")"
echo "test-windows: $(json_on JOB_ON "${jobs[@]}")" >&2
echo "unmapped=${unmapped:-0}"
