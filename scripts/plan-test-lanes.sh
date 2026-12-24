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
    .github/actions/pr-require-checks/test-bash/action.yml | .github/capabilities/pr-checks/run-bash-partition.ts)
      whole_bash=1
      ;;
    .github/actions/pr-require-checks/test-python/action.yml)
      whole_python=1
      ;;
    .github/actions/pr-require-checks/test-node/action.yml | .github/capabilities/pr-checks/run-outside-node-packages.ts)
      whole_node=1
      ;;
    .github/capabilities/pr-checks/install-partition-toolchains.ts | .github/capabilities/pr-checks/resolve-partition-flags.ts)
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
    .npmrc)
      node_pin=1
      changed+=(.node-version)
      ;;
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
    # shellcheck disable=SC2053 # false-positive: the right-hand side is a glob on purpose.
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
  [".github/scripts/upstream-apply-changelog"]=".github/workflows/upstream-apply-changelog.yml .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-select.yml .github/workflows/_upstream-apply-changelog-leg.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/_upstream-apply-changelog-native.yml .github/workflows/_upstream-apply-changelog-scan.yml .github/actions/run-upstream-write/action.yml .github/scripts/lib/"
  [".github/scripts/plugin-eval"]=".github/workflows/pr-run-plugin-evals.yml .github/workflows/pr-run-plugin-evals-leg.yml .github/workflows/_measure-skill-edit-pass.yml .github/scripts/lib/"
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

  py_all="$WORK/python"
  if ((! (whole_python || python_pin))); then
    py_all="$WORK/py-corpus"
    python_corpus >"$py_all"
  fi
  declare -a PY_ALL=()
  mapfile -t PY_ALL <"$py_all"

  declare -A BASH_LISTED=() BASH_SKIP_PURE=()
  while IFS= read -r bs; do
    [[ -z "$bs" ]] || BASH_LISTED["$bs"]=1
  done <"$WORK/bash"
  declare -a SKIPPED_HYBRID_ARR=()
  wrapper_rows=()
  read_list::into wrapper_rows "$WRAPPERS_LIST" --comments inline || exit 2
  for wrow in ${wrapper_rows[@]+"${wrapper_rows[@]}"}; do
    read -r wmode wpath wtargets_str <<<"$wrow"
    [[ -n "$wmode" && -n "$wpath" && -n "$wtargets_str" ]] || continue
    [[ -n "${BASH_LISTED[$wpath]+x}" ]] || continue
    read -r -a wpatterns <<<"$wtargets_str"
    all_covered=1
    for wp in "${wpatterns[@]}"; do
      if [[ "$wp" == *[\*\?\[]* ]]; then
        pat_matched=0
        for pyf in "${PY_ALL[@]}"; do
          # shellcheck disable=SC2053 # false-positive: glob match on purpose
          if [[ "$pyf" == $wp ]]; then
            pat_matched=1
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
      elif [[ ! -f "$wp" || -z "${PY_SELECTED[$wp]+x}" ]]; then
        all_covered=0
        break
      fi
    done
    if ((all_covered)); then
      if [[ "$wmode" == "pure" ]]; then
        BASH_SKIP_PURE["$wpath"]=1
      elif [[ "$wmode" == "hybrid" ]]; then
        SKIPPED_HYBRID_ARR+=("$wpath")
      fi
    fi
  done

  if ((${#BASH_SKIP_PURE[@]} > 0)); then
    while IFS= read -r bs; do
      [[ -z "$bs" || -n "${BASH_SKIP_PURE[$bs]+x}" ]] || printf '%s\n' "$bs"
    done <"$WORK/bash" >"$WORK/bash.filtered"
    mv "$WORK/bash.filtered" "$WORK/bash"
    bash_skipped_wrappers="$(printf '%s\n' "${!BASH_SKIP_PURE[@]}" | LC_ALL=C sort -u | jq -Rnc '[inputs]')"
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
    awk -v def="$DEFAULT_SECONDS" -v workers="$workers" -v runner="$runner" -v lane="$lane" -f "$ROOT/scripts/lib/suite-weights.awk" \
      "$SECONDS_LIST" "$serial" "$hybrid_skip" - |
    LC_ALL=C sort -t "$(printf '\t')" -k1,1nr -k4,4 |
    awk -F '\t' -v lane="$lane" -v budget="$budget" -v cap="$cap" -v force="$force" -v workers="$workers" -v coinstall="$coinstall" -v least="$least" -v tc_order="$SUITE_TOOLCHAIN_ORDER" \
      -f "$ROOT/scripts/lib/partition-placement.awk" -f "$ROOT/scripts/lib/partition-assignment.awk" \
      -f "$ROOT/scripts/lib/partition-slugs.awk" -f "$ROOT/scripts/lib/plan-lane-partitions.awk" || die "planning the $lane partitions failed"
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
  read -r -a patterns <<<"${pats:-${key%@*}}"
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
        # shellcheck disable=SC2053 # false-positive: the right-hand side is a glob on purpose.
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
for os in windows macos; do
  os_jobs=()
  for j in "${jobs[@]}"; do
    [[ "$j" == test-"$os"-* ]] && os_jobs+=("$j")
  done
  lanes="$(json_on JOB_ON "${os_jobs[@]}")"
  echo "${os}_lanes=$lanes"
  if [[ "$lanes" == "[]" ]]; then
    echo "run_$os=false"
  else
    echo "run_$os=true"
  fi
done
echo "windows_steps=$(json_on KEY_ON "${keys[@]}")"
echo "test-windows: $(json_on JOB_ON "${jobs[@]}")" >&2
echo "unmapped=${unmapped:-0}"
