#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2
# shellcheck source=lib/plugin-hook-assets.sh
. "$SCRIPT_DIR/lib/plugin-hook-assets.sh" || exit 2
base="" force=0 scope_only=0 standards_only=0 runs=3 budget_ms="" ref_ms="" ref_host_ms=1000 ref_files=400 sizes="120 2000 10000" pre_commit_mode=enforce reported=0 report_only_runs=1
parts_host_ms="46 40 0.97" share_commit="0.29 0.28 0.43" share_push="0.19 0.18 0.63"
desk_commit_ms=1934 desk_push_ms=1207 zero=0000000000000000000000000000000000000000
case "$(uname -s 2>/dev/null)" in
  MINGW* | MSYS* | CYGWIN*) platform=windows ;;
  *) platform=linux ;;
esac
if [[ "$platform" == windows ]]; then
  unset MSYS_NO_PATHCONV MSYS2_ARG_CONV_EXCL
  parts_host_ms="274 226 54.06" desk_commit_ms=20049 desk_push_ms=2934
fi

usage() {
  cat >&2 <<'EOF'
Time every pre-commit and pre-push entry that the root lefthook.yml, the standards configs
it loads and every shipped plugins/*/git-hooks/*.yml config hold, and fail a hook whose
entries that ran together
take longer than its budget: gitHookBudgetMs in components/check-defaults/check-defaults.json
of the standards checkout, or --budget-ms, for each of pre-commit and pre-push. Each hook
runs once per size in --sizes (lines in each fixture file, small to large), and
fails when any size runs over: the budget is a ceiling for every change size.
pre-commit runs on a throwaway fixture repository with the files staged. pre-push runs on
a shared clone of the real checkout, so its entries pay for the repository's size but
not for the change's: HEAD checked out with origin/main pointed at it, one fixture
commit adding the files on top, pushed as a new non-default branch. Where the root has
scripts/pre-push-branch-checks.sh, that commit also adds a comment line to it, so the hook
runs every whole-branch check, under HEAD's copy's default_deadline_ms (exit 2 when it has
none) scaled by the push reference ratio: a check that would be stopped on a push then
fails the gate in CI. An entry's log holds every run's output, so a check stopped in any
run counts. An entry the root
lefthook.yml names, by its own or its group's name (tags are not read), under that hook's
exclude_tags still runs and prints its time, so the plugin's other consumers see it, but
stays outside the hook's total, since lefthook skips it here: a missing tool or a pre-push
skip on it only prints, while a script that cannot start (exit 126 or 127) or whose tool
refuses an option still fails.
A plugin's entry excluded here is judged on its own: repositories that pull
lefthook-remote.yml run it on every commit, so it fails the gate when it alone takes longer
than its hook's scaled budget twice: over it once, it is timed again after the hook's other
entries, since one slow stretch of a runner can put a fast entry over. A second timing
that exits non-zero fails too. A hook whose total is over its scaled budget has its counted
entries timed again once, and each counts at the lower of its two times, or at its first
when the second run did not end the same way. The root's scripts/git-hook-over-budget.txt lists the entries
known to run over (<entry> <linux|windows> <lines>, # comments): a listed entry prints at that
--sizes size and every larger one, and is still judged at every smaller one.
A plugin entry the root's scripts/plugin-hook-ci-jobs.txt names, or any plugin entry when the
standards configs are found, is outside the total too, and judged on its own the same way.
An entry named in the root's scripts/git-hook-budget-exempt.txt (one name a line, # comments)
still runs and is judged like any other, but stays outside its hook's total at the largest
--sizes size only; at every smaller size it counts like any other entry.

The budget is calibrated per hook, so a slower runner does not flake: three reference
parts that run none of the hooks' code and do not grow with the repository are timed in
the same run: starts (bare python3, node, bash, git), files (git status over a generated
400-file tree, one node process reading and parsing it), each median of 5, and spawn (S,
below), since the hooks' scripts fork many short processes. Their values on the host that
set the budget are 46, 40 and 0.97 ms (Linux on WSL2, 24 CPUs, 2026-11-24, median of five
runs), which put pre-commit at 1934 ms and pre-push at 1207 ms, HEAD one commit past
origin/main. A hook's reference ratio weights each part's ratio to that host by the
share of the hook's own time that kind of work takes (former pwsh share moved to spawn):
pre-commit 0.29 starts, 0.28 files, 0.43 spawn; pre-push 0.19 starts, 0.18 files, 0.63
spawn. Its scaled budget is the budget x that ratio. Under Git Bash on Windows (MINGW, MSYS,
Cygwin) the desk is a Windows 11 host instead (Git Bash 5.3, 2026-12-03, each part the
median of five runs on a busy host): starts 274, files 226 and spawn 54.06 ms, pre-commit
20049 ms and pre-push 2934 ms. A Linux desk would read Windows' costlier process starts as
a slow runner and widen the budget by them (to about 30 s), the very cost a Windows commit
pays. Every run prints the hooks' own ratio (sum of entries / desk total) beside the
reference ratio; in CI it warns when they differ by over 30%. Raw seconds, the ratio and
the scaled budget all print; pass/fail is on the scaled budget.
Under a tracer (TracerPid not 0) the times print and nothing is judged.

The fixture sets checks.skipmissing to every tool the entries.json
files name, so an entry whose tool is not installed reports SKIPPED. Locally it is
listed as skipped with the tool, outside the total; under GITHUB_ACTIONS=true it fails
the gate with the tool's name, since CI installs every hook tool first. An entry whose glob
matches no fixture file does the same. Under GITHUB_ACTIONS=true, and with --standards, a
remote this gate cannot time stops it: one that is not melodic-software/standards, one whose
configs it cannot read, a config that holds no entry it can read or that the standards
checkout does not have, or a missing standards checkout. Otherwise that is a warning.

  scripts/check-git-hook-time-budget.sh [--base <ref> | --force] [--root <dir>]
                                        [--runs <n>] [--budget-ms <ms>] [--scope-only]
                                        [--ref-ms <ms>] [--ref-host-ms <ms>] [--sizes "<n> ..."]
                                        [--standards <dir>]

From another repository's CI, with this repository checked out at <plugins>, the tools
check-hook-budget-linux/action.yml installs on PATH, and the standards tree to time at <standards>:

  bash <plugins>/scripts/check-git-hook-time-budget.sh --standards <standards>

  --base <ref>     run only when the diff from <ref> touches lefthook.yml, .lefthook/**,
                   plugins/*/git-hooks/**, a hook plugin's lib/git-hooks/**, an asset
                   its git-hooks/entries.json lists, this script or one of its
                   scripts/git-hook-*.txt or plugin-hook-ci-jobs.txt lists, or adds or removes a
                   plugins/*/.claude-plugin/plugin.json; otherwise report not applicable
  --force          run whatever the diff
  --standards <dir> run whatever the diff, reading the standards remote from <dir>, and time
                   only what lefthook.yml loads, not the plugins' own entries. An entry
                   exclude_tags leaves out is judged on its own, since other repositories run it,
                   and fails like any other when its tool is missing
  --root <dir>     the repository whose hook entries are timed (default: this one)
  --runs <n>       runs per entry; an entry's time is the median (default 3)
  --budget-ms <ms> the budget of each hook on the reference host (default: gitHookBudgetMs)
  --ref-ms <ms>    time no reference: both hooks' ratio is <ms> / --ref-host-ms
  --ref-host-ms <ms> the divisor for --ref-ms (default 1000)
  --sizes "<n> ..." lines in each fixture file, one run of both hooks per size
                   (default "120 2000 10000")
  --pre-commit-mode <enforce|report>
                   enforce (default) fails when pre-commit exceeds its scaled budget;
                   report prints the full timing table and notice without failing pre-commit
                   on budget overage (missing standards, tool errors, and pre-push still fail).
                   Entries that only feed that notice run once and are not timed again; a
                   shipped or excluded entry, judged on its own, keeps --runs
  --scope-only     time nothing: print applies=true or applies=false on stdout (the
                   form GITHUB_OUTPUT takes), every other line on stderr

Each entry runs the way lefthook runs a remote's job: the remote's root is linked under
the fixture's .git/info/lefthook-remotes/ (a junction on Windows, where ln -s copies the
tree unless MSYS allows native links), and the entry's script runs from there with
its runner. A pre-push entry gets the remote name and URL as arguments and the pushed
ref on stdin; a run: command gets lefthook's {1} and {2} filled and a relative command
resolved against the tree it runs in (the push clone, for pre-push), else the repository,
so a script that checks the tree holding it sees the fixture range. Every pre-commit run
starts from the same staged files, so a formatter's rewrite does not carry over between
runs; a group with piped: true runs its members in order on one staged state, as
lefthook does, and is timed as one unit.

S, one no-op `bash -c :` spawn measured in the same run
(lib/references/hook-budget.md), also prints.

Under GITHUB_ACTIONS=true, a pre-push entry that exits non-zero or prints "left to CI"
or "was not checked" fails the gate: the pushed-and-passing run must execute every check.
Locally it is a warning. On Windows only, the line starting "pre-push-branch-checks.sh: on
Windows the pre-push checks are left to CI" is neither: there that hook leaves every check
to CI by design, so that is what a push there pays.

Exit 0 within budget or not applicable, 1 over budget, an entry not timed in CI, one that
could not start (exit 126 or 127) or one whose tool refused an option, 2 usage or setup error, or a remote that cannot be
timed in CI. Findings print on stderr.
EOF
  exit 2
}

while (($#)); do
  case "$1" in
    --base) base="${2:-}" && shift ;;
    --force) force=1 ;;
    --scope-only) scope_only=1 ;;
    --standards)
      STANDARDS_DIR="$(cd "${2:-}" 2>/dev/null && pwd)" || {
        echo "GIT HOOK TIME BUDGET: --standards ${2:-}: no such directory." >&2
        exit 2
      }
      standards_only=1 force=1
      shift
      ;;
    --root) ROOT="$(cd "${2:-}" && pwd)" || exit 2 && shift ;;
    --runs) runs="${2:-}" && shift ;;
    --budget-ms) budget_ms="${2:-}" && shift ;;
    --ref-ms) ref_ms="${2:-}" && shift ;;
    --ref-host-ms) ref_host_ms="${2:-}" && shift ;;
    --sizes) sizes="${2:-}" && shift ;;
    --pre-commit-mode) pre_commit_mode="${2:-}" && shift ;;
    *) usage ;;
  esac
  shift
done
[[ "$runs" =~ ^[1-9][0-9]*$ && "$budget_ms" =~ ^([1-9][0-9]*)?$ && "$ref_host_ms" =~ ^[1-9][0-9]*$ ]] || usage
[[ "$pre_commit_mode" == enforce || "$pre_commit_mode" == report ]] || usage
[[ -z "$ref_ms" || "$ref_ms" =~ ^[1-9][0-9]*$ ]] || usage
[[ "$sizes" =~ ^[1-9][0-9]*( [1-9][0-9]*)*$ ]] || usage
((force)) || [[ -n "$base" ]] || usage
if ((scope_only)); then
  exec 3>&1 1>&2
fi
not_applicable() {
  echo "GIT HOOK TIME BUDGET: not applicable: $1"
  ((scope_only)) && echo applies=false >&3
  exit 0
}

config="$ROOT/lefthook.yml"
[[ -f "$config" ]] || not_applicable "$config does not exist."

configs=("lefthook.yml")
has_remotes=0
std_dir=""
mapfile -t remote_cfgs < <(standards_cache::remote_configs "$config")
mapfile -t other_remotes < <(standards_cache::other_remotes "$config")
mapfile -t unread < <(standards_cache::unread_remotes "$config")
not_found=()
if ((${#remote_cfgs[@]} > 0)); then
  std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null || true)"
  for c in "${remote_cfgs[@]}"; do
    if [[ -n "$std_dir" && -f "$std_dir/$c" ]]; then
      configs+=("remote:$c")
      has_remotes=1
    else
      not_found+=("$c")
    fi
  done
fi
if ((! standards_only)); then
  for c in "$ROOT"/plugins/*/git-hooks/*.yml; do
    [[ -f "$c" ]] && configs+=("${c#"$ROOT"/}")
  done
fi

jobs_of() {
  local src="$ROOT/$1"
  [[ "$1" == remote:* ]] && src="$std_dir/${1#remote:}"
  standards_cache::hook_jobs "$1" "$src"
}

jobs=()
for c in "${configs[@]}"; do
  if ! listed="$(jobs_of "$c")" && [[ "$c" != remote:* ]]; then
    echo "GIT HOOK TIME BUDGET: $c: its hook jobs cannot be listed, so none of them would be timed. Fix: correct what the line above names. Not a fix: taking the entry or the file out." >&2
    exit 2
  fi
  config_jobs=()
  [[ -z "$listed" ]] || mapfile -t config_jobs <<<"$listed"
  jobs+=("${config_jobs[@]}")
  ((${#config_jobs[@]})) || [[ "$c" != remote:* ]] || unread+=("${c#remote:}")
done
declare -A excluded=()
while IFS= read -r x; do excluded[$x]=1; done < <(standards_cache::exclude_tags "$config")
excluded_here() { [[ -n "${excluded[$1$'\t'$2]:-}" || (-n "$3" && -n "${excluded[$1$'\t'${3##*:}]:-}") ]]; }
declare -A hook_parallel=(["pre-commit"]=0 ["pre-push"]=0)
while IFS= read -r x; do [[ -n "$x" ]] && hook_parallel[$x]=1; done < <(awk '
  /^[^ #]/ { ev = $0; sub(/:.*/, "", ev); next }
  (ev == "pre-commit" || ev == "pre-push") && /^[ \t]{2}parallel:[ \t]*true([ \t]*(#.*)?)$/ { print ev }
' "$config")
declare -A exempt=()
if [[ -f "$ROOT/scripts/git-hook-budget-exempt.txt" ]]; then
  while read -r x _; do [[ -z "$x" || "$x" == \#* ]] || exempt[$x]=1; done <"$ROOT/scripts/git-hook-budget-exempt.txt"
fi
ci_list=scripts/plugin-hook-ci-jobs.txt
declare -A ci_only=()
if [[ -f "$ROOT/$ci_list" ]]; then
  while read -r x _; do [[ -z "$x" || "$x" == \#* ]] || ci_only[$x]=1; done <"$ROOT/$ci_list"
fi
declare -A over_from=()
over_list=scripts/git-hook-over-budget.txt
if [[ -f "$ROOT/$over_list" ]]; then
  while read -r x os from _; do
    [[ -n "$x" && "$x" != \#* ]] || continue
    [[ "$os" =~ ^(linux|windows)$ && "$from" =~ ^[1-9][0-9]{0,8}$ ]] || {
      echo "GIT HOOK TIME BUDGET: $over_list: want <entry> <linux|windows> <lines>, got: $x $os $from" >&2
      exit 2
    }
    [[ "$os" != "$platform" ]] || over_from[$x]=$from
  done <"$ROOT/$over_list"
fi
no_entry="no hook config holds a pre-commit or pre-push entry."
((${#jobs[@]} + ${#unread[@]} + ${#other_remotes[@]} + ${#not_found[@]})) || not_applicable "$no_entry"

if ((! force)); then
  (cd "$ROOT" && gate_entry::require_base "$base" "GIT HOOK TIME BUDGET: base $base is not a commit in this clone.")
  records="$(mktemp)" || exit 2
  trap 'rm -f "$records"' EXIT
  mapfile -t watched < <(plugin_hook_assets::inputs)
  watched+=(lefthook.yml '.lefthook/*' 'plugins/*/git-hooks/*' scripts/check-git-hook-time-budget.sh scripts/git-hook-budget-exempt.txt "$over_list" "$ci_list" .github/actions/pr-require-checks/check-hook-budget-linux/action.yml .github/actions/pr-require-checks/check-hook-budget-windows/action.yml .github/scripts/pr-require-checks/resolve-linux-hook-budget-scope.sh .github/scripts/pr-require-checks/run-hook-time-budget.sh)
  for c in "${configs[@]:1}"; do
    plugin="${c%/git-hooks/*}"
    [[ "$plugin" != "$c" ]] || continue
    watched+=("$plugin/lib/git-hooks/*")
    entries="$ROOT/$plugin/git-hooks/entries.json"
    if [[ -f "$entries" ]]; then
      plugin_hook_assets::list "$entries" >"$records" || exit 2
      while IFS= read -r -d '' a; do watched+=("$plugin/$a"); done <"$records"
    fi
  done
  queue=()
  for line in "${jobs[@]}"; do
    IFS=$'\037' read -r cfg _ _ _ kind val _ <<<"$line"
    [[ "$cfg" == lefthook.yml && "$kind" == run ]] || continue
    first=${val%% *}
    [[ -f "$ROOT/$first" ]] && queue+=("$first")
  done
  declare -A seen=()
  while ((${#queue[@]})); do
    f=${queue[0]}
    queue=("${queue[@]:1}")
    [[ -z "${seen[$f]:-}" ]] || continue
    seen[$f]=1
    watched+=("$f")
    while IFS= read -r token; do
      while [[ -n "$token" ]]; do
        if [[ -f "$ROOT/${f%/*}/$token" ]]; then
          queue+=("$(realpath -m --relative-to="$ROOT" "$ROOT/${f%/*}/$token")")
          break
        elif [[ -f "$ROOT/$token" ]]; then
          queue+=("$(realpath -m --relative-to="$ROOT" "$ROOT/$token")")
          break
        fi
        [[ "$token" == */* ]] || break
        token=${token#*/}
      done
    done < <(sed -E -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*(echo|printf)[[:space:]]/d' -e 's/[[:space:]]#.*//' "$ROOT/$f" |
      grep -oE '[A-Za-z0-9_./-]+\.(sh|mjs|py|awk)' | sort -u)
  done
  hit=""
  git -C "$ROOT" diff --no-renames --name-status -z "$base"...HEAD -- >"$records" || exit 2
  while IFS= read -r -d '' status || [[ -n "$status" ]]; do
    if ! IFS= read -r -d '' f || [[ -z "$f" || "$status" != [ADMT] ]]; then
      echo "GIT HOOK TIME BUDGET: invalid git diff record." >&2
      exit 2
    fi
    if [[ "$status" == [AD] && "$f" =~ ^plugins/[^/]+/[.]claude-plugin/plugin[.]json$ ]]; then
      hit="$f" && break
    fi
    for w in "${watched[@]}"; do
      # shellcheck disable=SC2053 # false-positive: the right side is a glob pattern
      [[ "$f" == $w ]] && hit="$f" && break 2
    done
  done <"$records"
  rm -f "$records"
  trap - EXIT
  if [[ -z "$hit" ]]; then
    not_applicable "the change touches no git-hook config, hook script or script a hook entry calls, and adds or removes no plugin."
  fi
  printf 'GIT HOOK TIME BUDGET: %q changed; timing the git-hook entries.\n' "$hit"
fi
if ((scope_only)); then
  echo applies=true >&3
  exit 0
fi
not_timed() {
  local what=$1 fix=$2
  if [[ "${GITHUB_ACTIONS:-}" == true ]] || ((standards_only)); then
    echo "FAIL: lefthook.yml: $what, so their time was not measured. $fix" >&2
    exit 2
  fi
  echo "WARNING: lefthook.yml: $what, so their time is not measured. $fix"
}
((${#unread[@]} == 0)) || not_timed "this gate can read no hook entry in ${unread[*]}" \
  "Fix: write a remote as '- git_url: <url>' with 'configs:' and one '- <path>' a line under it. For a file in a form scripts/lib/standards-cache-hook-jobs.awk does not read, such as jobs written on one line, teach it that form. Not a fix: removing the remote or the file."
((${#other_remotes[@]} == 0)) || not_timed "it loads hooks from ${other_remotes[*]}, and this gate times only the melodic-software/standards remote" \
  "Fix: move the hooks to melodic-software/standards, or make this gate find that remote. Not a fix: a form of the remote this gate does not see."
if ((${#not_found[@]})) && [[ -n "$std_dir" ]]; then
  not_timed "$std_dir does not have the standards files it loads: ${not_found[*]}" \
    "Fix: correct the path under remotes if the file moved, or use a standards checkout that has it. Not a fix: dropping a file that still exists from lefthook.yml."
elif ((${#not_found[@]})); then
  not_timed "there is no standards checkout with the files it loads: ${not_found[*]}" \
    "Fix: check out melodic-software/standards and set STANDARDS_DIR to it; in a clone, lefthook install also fetches it. Not a fix: dropping the files from lefthook.yml."
fi
((${#jobs[@]})) || not_applicable "$no_entry"
if [[ -z "$budget_ms" ]]; then
  budget_reader=components/check-defaults/git-hook-budget.sh
  budget_std_dir="$(standards_cache::dir "$ROOT" "$budget_reader")" || {
    echo "GIT HOOK TIME BUDGET: no standards checkout has $budget_reader, which reads the hook budget, so no hook can be judged. Fix: run lefthook install --force in this clone, or set STANDARDS_DIR to a current checkout of melodic-software/standards. Not a fix: a budget written in this script." >&2
    exit 2
  }
  # shellcheck source=/dev/null
  . "$budget_std_dir/$budget_reader" && read_git_hook_budget_ms budget_ms || exit 2
fi

now_us() { printf '%s' "${EPOCHREALTIME//[!0-9]/}"; }
median() { sort -n | awk '{ v[NR] = $1 } END { print v[int((NR + 1) / 2)] }'; }
secs() { awk -v us="$1" 'BEGIN { printf "%.3f s", us / 1e6 }'; }
in_s() { awk -v us="$1" -v s="$S" 'BEGIN { printf "%.0f S", us / s }'; }

S="$(for _ in {1..21}; do t0=$(now_us) && bash -c : && echo $(($(now_us) - t0)); done | median)"
((S > 0)) || S=1

fx="$(mktemp -d)" || exit 2
refdir="$(mktemp -d)" || exit 2
pp="$(mktemp -d)" || exit 2
temp_dirs=("$fx" "$refdir" "$pp")
trap 'rm -rf "${temp_dirs[@]}"' EXIT
if [[ "$platform" == windows ]]; then
  fx="$(cygpath -m "$fx")" || exit 2
  pp="$(cygpath -m "$pp")" || exit 2
fi

part_starts() {
  python3 -c 0
  node -e 0
  bash -c :
  git --version >/dev/null
}
part_files() {
  git -C "$refdir" status --porcelain --untracked-files=all >/dev/null
  node -e '
    const fs = require("fs");
    let n = 0;
    for (const e of fs.readdirSync(process.argv[1], { recursive: true, withFileTypes: true }))
      if (e.isFile()) n += JSON.stringify(JSON.parse(fs.readFileSync(e.parentPath + "/" + e.name, "utf8"))).length;
    process.stdout.write(String(n));
  ' "$refdir/tree" >/dev/null
}
ratio_of() {
  awk -v s="$1" -v m="${parts_ms[*]}" -v h="$parts_host_ms" 'BEGIN {
    split(s, a, " "); split(m, b, " "); split(h, c, " ")
    for (i = 1; i <= 3; i++) r += a[i] * b[i] / c[i]
    printf "%.4f", r
  }'
}
if [[ -n "$ref_ms" ]]; then
  ratio_commit="$(awk -v a="$ref_ms" -v b="$ref_host_ms" 'BEGIN { printf "%.4f", a / b }')"
  ratio_push=$ratio_commit
  ref_line="reference workload: $ref_ms ms; reference host: $ref_host_ms ms; ratio $(awk -v r="$ratio_commit" 'BEGIN { printf "%.2f", r }') for both hooks"
else
  for tool in python3 node; do
    command -v "$tool" >/dev/null 2>&1 || {
      echo "GIT HOOK TIME BUDGET: $tool is not installed, so the reference workload cannot run." >&2
      exit 2
    }
  done
  git init -q "$refdir"
  mkdir -p "$refdir/tree"
  for ((i = 0; i < ref_files; i++)); do
    printf '{"name": "item-%d", "lines": ["one", "two", "three"], "n": %d}\n' "$i" "$i" >"$refdir/tree/$((i % 20))-$i.json"
  done
  : >"$refdir/starts" && : >"$refdir/files"
  for _ in 1 2 3 4 5; do
    for p in starts files; do
      t0=$(now_us)
      "part_$p"
      echo $((($(now_us) - t0) / 1000)) >>"$refdir/$p"
    done
  done
  parts_ms=("$(median <"$refdir/starts")" "$(median <"$refdir/files")" "$(awk -v s="$S" 'BEGIN { printf "%.2f", s / 1e3 }')")
  ratio_commit="$(ratio_of "$share_commit")"
  ratio_push="$(ratio_of "$share_push")"
  read -r h_starts h_files h_spawn <<<"$parts_host_ms"
  ref_line="reference workload: $((parts_ms[0] + parts_ms[1])) ms: starts ${parts_ms[0]} ms (desk $h_starts), files ${parts_ms[1]} ms (desk $h_files), median of 5 each; spawn S ${parts_ms[2]} ms (desk $h_spawn); $platform desk"
fi
limit_of() { awk -v b="$budget_ms" -v r="$1" 'BEGIN { printf "%.0f", b * 1000 * r }'; }
deadline_ms=""
if hook_src="$(git -C "$ROOT" show HEAD:scripts/pre-push-branch-checks.sh 2>/dev/null)"; then
  deadline_ms="$(sed -n 's/^default_deadline_ms=\([0-9][0-9]*\)$/\1/p' <<<"$hook_src" | head -n 1)"
  [[ -n "$deadline_ms" ]] || {
    echo "GIT HOOK TIME BUDGET: HEAD's scripts/pre-push-branch-checks.sh has no default_deadline_ms=<ms> line, so the branch checks' deadline is unknown." >&2
    exit 2
  }
fi
PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS="$(awk -v d="${deadline_ms:-$budget_ms}" -v r="$ratio_push" 'BEGIN { printf "%.0f", d * r }')"
export PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS
tracer="$(awk '/^TracerPid:/ { print $2 }' /proc/$$/status 2>/dev/null)"
g() { git -C "$fx" -c user.name=fixture -c user.email=fixture@noreply.github.com -c commit.gpgsign=false "$@"; }
g init -q -b main
mkdir -p "$fx/.git/no-hooks" "$fx/.git/info/lefthook-remotes" "$fx/docs/conventions"
g config core.hooksPath "$fx/.git/no-hooks"
g config core.autocrlf false
tools="$(cat "$ROOT"/plugins/*/git-hooks/entries.json 2>/dev/null | jq -rs '[.[].entries[].tools[]?] + ["pygments"] | unique | join(",")' 2>/dev/null)"
g config checks.skipmissing "${tools:-pygments}"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=checks.skipmissing GIT_CONFIG_VALUE_0="${tools:-pygments}"
link_remote_dir() {
  local dst="$1" src="$2"
  mkdir -p "$(dirname "$dst")" || return 2
  if [[ "$platform" == windows ]]; then
    local link target
    link="$(cygpath -w "$dst")" target="$(cygpath -w "$src")"
    MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' cmd /c mklink /J "$link" "$target" </dev/null >/dev/null || return 2
  else
    ln -s "$src" "$dst" || return 2
  fi
}

MAIN_ROOT="$ROOT"
if _common_dir="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [[ "${_common_dir##*/}" == .git ]]; then
  MAIN_ROOT="${_common_dir%/*}"
fi
if [[ -d "$ROOT/node_modules/.bin" ]]; then
  export PATH="$ROOT/node_modules/.bin:$PATH"
elif [[ "$MAIN_ROOT" != "$ROOT" && -d "$MAIN_ROOT/node_modules/.bin" ]]; then
  export PATH="$MAIN_ROOT/node_modules/.bin:$PATH"
fi

link_remote_dir "$fx/.git/info/lefthook-remotes/repo" "$ROOT" || {
  echo "GIT HOOK TIME BUDGET: could not link $ROOT into the fixture, so no entry can run from the remote root." >&2
  exit 2
}
if [[ -n "$std_dir" ]]; then
  link_remote_dir "$fx/.git/info/lefthook-remotes/standards" "$std_dir" || {
    echo "GIT HOOK TIME BUDGET: could not link standards remote $std_dir into the fixture." >&2
    exit 2
  }
fi
find "$ROOT/docs/conventions" -maxdepth 1 -type f -exec cp {} "$fx/docs/conventions/" \; 2>/dev/null
if [[ -d "$ROOT/config" ]]; then
  mkdir -p "$fx/config"
  find "$ROOT/config" -maxdepth 1 -type f -exec cp {} "$fx/config/" \; 2>/dev/null
fi
for f in .editorconfig _typos.toml ruff.toml .ruff-standards.toml biome.jsonc .markdownlint-cli2.jsonc PSScriptAnalyzerSettings.psd1 automation.json; do
  [[ -f "$ROOT/$f" ]] || continue
  cp "$ROOT/$f" "$fx/$f"
done
[[ -f "$fx/automation.json" ]] || echo '{ "checks": {} }' >"$fx/automation.json"
[[ -f "$fx/ruff.toml" ]] || : >"$fx/ruff.toml"
[[ -f "$fx/biome.jsonc" ]] || echo '{}' >"$fx/biome.jsonc"
[[ -f "$fx/.markdownlint-cli2.jsonc" ]] || echo '{}' >"$fx/.markdownlint-cli2.jsonc"
[[ -f "$fx/PSScriptAnalyzerSettings.psd1" ]] || cat >"$fx/PSScriptAnalyzerSettings.psd1" <<'EOF'
@{
    Rules = @{
        PSPlaceOpenBrace           = @{ Enable = $true; OnSameLine = $true; NewLineAfter = $true; IgnoreOneLineBlock = $true }
        PSPlaceCloseBrace          = @{ Enable = $true; NewLineAfter = $false; IgnoreOneLineBlock = $true }
        PSUseConsistentIndentation = @{ Enable = $true; Kind = 'space'; IndentationSize = 4 }
        PSUseConsistentWhitespace  = @{ Enable = $true; CheckOpenBrace = $true; CheckOpenParen = $true; CheckOperator = $true; CheckSeparator = $true }
        PSAvoidUsingCmdletAliases  = @{ Enable = $true }
    }
}
EOF
printf 'fixture\n' >"$fx/README.md"
g add -A && g commit -q -m base || exit 2
base_sha="$(g rev-parse HEAD)"
g update-ref refs/remotes/origin/main "$base_sha"
g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

write_file() {
  mkdir -p "$wdir/${1%/*}"
  {
    [[ -z "$3" ]] || printf '%s\n' "$3"
    # shellcheck disable=SC2059 # false-positive: every caller passes a literal format
    for ((i = 1; i <= lines; i++)); do printf -- "$2\n" "$i" "$i"; done
    [[ -z "${4:-}" ]] || printf '%s\n' "$4"
  } >"$wdir/$1"
}
write_fixture() {
  wdir=$1 lines=$2
  write_file src/one.sh 'echo "value %d of %d"' '#!/usr/bin/env bash'
  write_file src/two.sh 'printf "%%s\\n" "line %d of %d"' '#!/usr/bin/env bash'
  write_file src/shell-tool 'echo "value %d of %d"' '#!/usr/bin/env bash'
  chmod +x "$wdir/src/one.sh" "$wdir/src/two.sh" "$wdir/src/shell-tool"
  write_file src/three.py 'print("line %d of %d")' ''
  write_file src/four.js 'export const value%d = "item-%d";' ''
  write_file src/five.ts 'export const total%d: number = %d;' ''
  write_file src/six.go 'var value%d = "item-%d"' 'package fixture'
  write_file src/seven.ps1 "Write-Output 'line %d of %d'" $'git --version\ncurl --version\ndocker --version\njq --version'
  write_file docs/eight.md '- Item %d: the fixture lists entry %d.' $'# Fixture list\n'
  write_file docs/nine.md 'Line %d of the fixture guide, item %d.' $'# Fixture guide\n'
  write_file config/ten.json '  "key_%d": %d,' '{' '  "end": 0
}'
  write_file .github/workflows/eleven.yml '      - run: echo "value %d of %d"' $'name: Fixture\non: push\npermissions: {}\njobs:\n  list:\n    runs-on: ubuntu-24.04\n    timeout-minutes: 5\n    steps:'
  write_file image/Dockerfile 'LABEL item%d="entry-%d"' 'FROM scratch'
  write_file src/twelve.jq '  "entry-%d", %d,' $'def entry($item): "item-\\($item)";\n[' $'  0\n] | entry(length)'
  write_file config/thirteen.toml 'key_%d = "item-%d"' ''
  write_file src/fourteen.gd 'var value_%d := "item-%d"' $'extends Node\n'
  write_file src/fifteen.sql "INSERT INTO items (id, name) VALUES (%d, 'item-%d');" ''
  write_file src/sixteen.service 'Environment=ITEM_%d=item-%d' $'[Unit]\nDescription=Fixture\n[Service]\nType=oneshot\nExecStart=/bin/true'
}
no_match="GIT HOOK TIME BUDGET: no fixture file matches this entry's glob"

run_entry() {
  local cfg=$1 runner=$2 kind=$3 val=$4 ev=$5 args=$6 globs=$7 excludes=$8 dir path
  shift 8
  if [[ "$kind" == run ]]; then
    local i=1 a first=${val%% *}
    for a in "$@"; do
      val=${val//"{$i}"/$a}
      i=$((i + 1))
    done
    [[ "$first" != /* && ! -e "$first" && -e "$ROOT/$first" ]] && val="$ROOT/$val"
    sh -c "$val" "$ev" "$@"
    return
  fi
  if [[ "$cfg" == remote:* ]]; then
    dir="$repo/.git/info/lefthook-remotes/standards"
  elif [[ "$cfg" == lefthook.yml ]]; then
    dir="$ROOT"
  else
    dir="$fx/.git/info/lefthook-remotes/repo"
  fi
  path="$dir/.lefthook/$ev/$val"
  [[ -f "$path" ]] || {
    echo "no such script: .lefthook/$ev/$val" >&2
    return 127
  }
  local -a call_args=("$@")
  if [[ "$args" == *"{staged_files}"* ]]; then
    local -a staged=() matched=()
    mapfile -t staged < <(git diff --cached --name-only --diff-filter=ACMR 2>/dev/null)
    if ((${#staged[@]} > 0)); then
      mapfile -t matched < <(printf '%s\n' "${staged[@]}" | standards_cache::filter_paths "$globs" "$excludes")
    fi
    if ((${#matched[@]} == 0)); then
      echo "$no_match"
      return 0
    fi
    call_args=("${matched[@]}")
  fi
  if [[ -n "$runner" ]]; then
    $runner "$path" "${call_args[@]}"
  else
    "$path" "${call_args[@]}"
  fi
}

log_head() { grep -v -E "^pre-push-branch-checks\.sh: this push's checks took [0-9]+ ms.* report it so the slow check" "$1" | head -n 5; }

left_to_ci() { awk -v win="$platform" '/left to CI|was not checked/ && !(win == "windows" && /^pre-push-branch-checks\.sh: on Windows the pre-push checks are left to CI /) { f = 1 } END { exit !f }' "$1"; }

speed_up="make it read only the staged files (pre-commit) or the pushed range (pre-push), start fewer processes, and pass its tool every file in one call."
still_over="If it is still over, report the measured times: moving a check to CI is the owner's decision."
not_a_fix="Not a fix: a name in lefthook.yml exclude_tags, a row in scripts/git-hook-budget-exempt.txt or $over_list, a higher --budget-ms, or smaller --sizes."
refused_option='(unrecogni[sz]ed|unknown|invalid|illegal) (option|flag|argument)|unexpected argument'
over=0
counted=0
judge_entry() {
  local k=$1 name=$2 ev=$3 lenient=$4 log="$fx/.git/m$1.log" rc=0 us missing refused ci="${GITHUB_ACTIONS:-}"
  counted=0
  ((lenient)) && ci=""
  us="$(median <"$fx/.git/m$k.us")"
  [[ -s "$fx/.git/m$k.rc" ]] && rc="$(head -n 1 "$fx/.git/m$k.rc")"
  if grep -qxF "$no_match" "$log"; then
    if [[ "$ci" == true ]]; then
      printf '  %-48s %9s  FAIL: no fixture file matches its glob, so its time was not measured. Fix: in claude-code-plugins, add a file it matches to write_fixture in scripts/check-git-hook-time-budget.sh. Not a fix: excluding the entry or changing its glob.\n' "$name" - >&2
      over=1
    else
      printf '  %-48s %9s  not timed: no fixture file matches its glob\n' "$name" -
    fi
    return
  fi
  missing="$(sed -n 's/.*SKIPPED: \(.*\) (missing).*/\1/p; s/.*NOTICE: \([^ ]*\) missing.*/\1/p; s/^FAIL: \([^ ]*\) missing\..*/\1/p; s/^standards-[a-z0-9-]*: \([^ ]*\)[^:]* is not on PATH.*/\1/p; s/^standards-[a-z0-9-]*: \([^ ]*\)[^:]* is not installed.*/\1/p' "$log" | head -n 1)"
  if [[ -n "$missing" && "$ci" == true ]]; then
    printf '  %-48s %9s  FAIL: %s is not installed on this runner, so the time was not measured. Fix: install it in the step list of the job that runs this gate. Not a fix: excluding or exempting the entry.\n' "$name" - "$missing" >&2
    over=1
    return
  elif [[ -n "$missing" ]]; then
    printf '  %-48s %9s  skipped: %s is not installed\n' "$name" - "$missing"
    return
  fi
  printf '  %-48s %9s  %7s  exit %s\n' "$name" "$(secs "$us")" "$(in_s "$us")" "$rc"
  if ((rc == 126 || rc == 127)); then
    echo "FAIL: $name could not start (exit $rc), so its time was not measured. Fix what it reports below, usually a missing script or runner. Not a fix: excluding the entry." >&2
    log_head "$log" | sed 's/^/    | /' >&2
    over=1
    return
  elif ((rc != 0)) && refused="$(grep -m 1 -iE "$refused_option" "$log")"; then
    echo "FAIL: $name ran a tool that refused an option (exit $rc: $refused), so its time was not measured. Fix: put the version of that tool that ci-workflows pins first on PATH. Not a fix: dropping the option or excluding the entry." >&2
    over=1
    return
  elif [[ "$ev" == pre-push ]] && { ((rc != 0)) || left_to_ci "$log"; }; then
    if [[ "$ci" == true ]]; then
      echo "FAIL: $name did not run every check on the pushed range (exit $rc). Fix what it reports below: an error, or a check too slow for its deadline. Not a fix: a longer deadline." >&2
      { grep -m 5 -E 'left to CI|was not checked' "$log" || log_head "$log"; } | sed 's/^/    | /' >&2
      over=1
    else
      echo "    WARNING: $name did not run every check on the pushed range (exit $rc); in CI this fails:"
      { grep -m 5 -E 'left to CI|was not checked' "$log" || log_head "$log"; } | sed 's/^/    | /'
    fi
  elif ((rc != 0)); then
    echo "    WARNING: $name exited $rc on the fixture, so its time may not cover a full run:"
    log_head "$log" | sed 's/^/    | /'
  fi
  counted=1
}

judge_shipped() {
  local name=$1 us=$2 a=$3 b=$4 c=$5 from="${over_from[$1]:-}"
  ((us > limit_us)) || return 0
  [[ -z "$tracer" || "$tracer" == 0 ]] || return 0
  if [[ -n "$from" ]] && ((size_now >= from)); then
    echo "    over the $(secs "$limit_us") budget for the repositories that run it: known ($over_list)"
    return 0
  fi
  echo "    over the $(secs "$limit_us") budget for the repositories that run it: timed again below"
  again+=("$a $b $c $us $name")
}

report_only() { [[ "$1" == pre-commit && "$pre_commit_mode" == report ]]; }

shipped_here() { [[ "$1" == plugins/* ]] && { ((has_remotes)) || [[ -n "${ci_only[$2]:-}" || (-n "$3" && -n "${ci_only[${3#*:}]:-}") ]]; }; }

unit_runs() {
  local ev=$1 c cfg name grp
  if report_only "$ev"; then
    for ((c = $2; c < $3; c++)); do
      IFS=$'\037' read -r cfg _ name _ _ _ grp _ <<<"${rows[c]}"
      if excluded_here "$ev" "$name" "$grp" || shipped_here "$cfg" "$name" "$grp"; then
        printf '%s' "$runs"
        return
      fi
    done
    printf '%s' "$report_only_runs"
  else
    printf '%s' "$runs"
  fi
}

time_rows() {
  local times=$1 a=$2 b=$3 c cfg name runner kind val args globs excludes t0
  shift 3
  for ((c = a; c < b; c++)); do : >"$fx/.git/m$c.us" && : >"$fx/.git/m$c.rc" && : >"$fx/.git/m$c.log"; done
  for _ in $(seq 1 "$times"); do
    [[ -z "$tree" ]] || { g read-tree "$tree" && g checkout-index -a -f; }
    for ((c = a; c < b; c++)); do
      IFS=$'\037' read -r cfg _ name runner kind val _ _ _ args globs excludes _ <<<"${rows[c]}"
      t0=$(now_us)
      (cd "$repo" && run_entry "$cfg" "$runner" "$kind" "$val" "$ev" "$args" "$globs" "$excludes" "$@" <<<"$push_ref") >>"$fx/.git/m$c.log" 2>&1 || echo "$?" >>"$fx/.git/m$c.rc"
      echo $(($(now_us) - t0)) >>"$fx/.git/m$c.us"
    done
  done
}

time_again() {
  local row a b c first name us rc
  for row in "${again[@]}"; do
    read -r a b c first name <<<"$row"
    time_rows "$runs" "$a" "$b" "$@"
    us="$(median <"$fx/.git/m$c.us")"
    if ((us > limit_us)); then
      over=1
      echo >&2 "FAIL: $name alone took $(secs "$first"), then $(secs "$us") when timed again, over the scaled budget of $(secs "$limit_us") both times. This repository does not run it, but the repositories that load it run it on every commit. Fix: $speed_up $still_over $not_a_fix"
    elif [[ -s "$fx/.git/m$c.rc" ]]; then
      over=1
      rc="$(head -n 1 "$fx/.git/m$c.rc")"
      echo >&2 "FAIL: $name alone took $(secs "$first"), over the scaled budget of $(secs "$limit_us"), then exited $rc when timed again, so the second time does not show it is fast enough. Fix the error below, then $speed_up $still_over $not_a_fix"
      log_head "$fx/.git/m$c.log" | sed 's/^/    | /' >&2
    else
      echo "  $name timed again: $(secs "$us"), within the $(secs "$limit_us") budget"
    fi
  done
}

unit_time() {
  local parallel=$1 k us
  local -a files=()
  shift
  for k in "$@"; do files+=("$fx/.git/m$k.us"); done
  if ! us="$(paste "${files[@]}" | awk -v parallel="$parallel" '{ s = 0; m = 0; for (f = 1; f <= NF; f++) { s += $f; if ($f + 0 > m) m = $f + 0 } print (parallel ? m : s) }' | median)" ||
    [[ ! "$us" =~ ^[1-9][0-9]*$ ]]; then
    echo "GIT HOOK TIME BUDGET: could not read the recorded times in ${files[*]}, so the hook's time is unknown." >&2
    return 2
  fi
  printf '%s' "$us"
}

unit_outcome() {
  local c
  for ((c = $1; c < $2; c++)); do
    tr '\n' , <"$fx/.git/m$c.rc"
    left_to_ci "$fx/.git/m$c.log" && printf 'left to CI'
    printf ';'
  done
}

sum_or_longest() {
  local ev_name=$1
  shift
  if ((hook_parallel[$ev_name] == 1)); then
    local -A lane_us=()
    local idx=0 entry tg u key max_u=0
    for entry in "$@"; do
      IFS=$'\037' read -r tg u <<<"$entry"
      key="${tg:-#$idx}"
      lane_us[$key]=$((${lane_us[$key]:-0} + u))
      ((lane_us[$key] > max_u)) && max_u=${lane_us[$key]}
      ((idx++))
    done
    printf '%s' "$max_u"
  else
    local entry u sum_u=0
    for entry in "$@"; do
      IFS=$'\037' read -r _ u <<<"$entry"
      sum_u=$((sum_u + u))
    done
    printf '%s' "$sum_u"
  fi
}

sum_entries() {
  local entry u sum_u=0
  for entry in "$@"; do
    IFS=$'\037' read -r _ u <<<"$entry"
    sum_u=$((sum_u + u))
  done
  printf '%s' "$sum_u"
}

time_total_again() {
  local row a b parallel first at outcome counted_rows name lane us parts
  local -a entries=()
  echo "  the total of $(secs "$total") is over the $(secs "$limit_us") budget: counted entries timed again, each judged on its lower time"
  slow_us=0
  for row in "${units[@]}"; do
    IFS=$'\037' read -r a b parallel first at outcome counted_rows name lane <<<"$row"
    time_rows "$runs" "$a" "$b" "$@"
    IFS=' ' read -r -a parts <<<"$counted_rows"
    us="$(unit_time "$parallel" "${parts[@]}")" || exit 2
    echo "  $name timed again: $(secs "$us")"
    if ((us > first)) || [[ "$(unit_outcome "$a" "$b")" != "$outcome" ]]; then us=$first; fi
    entries+=("$lane"$'\037'"$us")
    ((us > slow_us)) && slow_us=$us && slow=$name && slow_at=$at
  done
  total="$(sum_or_longest "$ev" "${entries[@]}")"
  sum_total="$(sum_entries "${entries[@]}")"
}

entry_file() {
  local cfg=$1 ev=$2 kind=$3 val=$4
  if [[ "$kind" == run ]]; then
    printf '%s' "$val"
  elif [[ "$cfg" == remote:* ]]; then
    printf 'melodic-software/standards: .lefthook/%s/%s' "$ev" "$val"
  else
    printf '.lefthook/%s/%s' "$ev" "$val"
  fi
}

time_hook() {
  local ev=$1 what=$2 repo=$3 line cfg e name kind val grp piped gpar g2 top_grp lane total=0 sum_total=0 slow="" slow_us=0 slow_at="" tree="" push_ref
  local i j k n us unit_us unit_name unit_at part_us ex shipped lenient limit_us parallel
  local desk_ms=$desk_commit_ms ratio=$ratio_commit reported_runs=""
  [[ "$ev" == pre-push ]] && desk_ms=$desk_push_ms && ratio=$ratio_push
  limit_us="$(limit_of "$ratio")"
  local -a rows=() again=() units=() total_entries=() parts
  shift 3
  [[ "$repo" == "$fx" ]] && tree="$(g write-tree)"
  push_ref="refs/heads/hook-budget-check $(git -C "$repo" rev-parse HEAD) refs/heads/hook-budget-check $zero"
  echo
  report_only "$ev" && reported_runs=", $report_only_runs for an entry that is only reported"
  echo "$ev ($what), median of $runs run(s) per entry${reported_runs}; a piped group runs its members in order on one staged state:"
  for line in "${jobs[@]}"; do
    IFS=$'\037' read -r _ e _ <<<"$line"
    [[ "$e" == "$ev" ]] && rows+=("$line")
  done
  n=${#rows[@]}
  i=0
  while ((i < n)); do
    IFS=$'\037' read -r _ _ name _ _ _ grp piped gpar _ _ _ top_grp <<<"${rows[i]}"
    j=$((i + 1))
    if [[ -n "$grp" && ("$piped" == 1 || "$gpar" == 1) ]]; then
      while ((j < n)); do
        IFS=$'\037' read -r _ _ _ _ _ _ g2 _ <<<"${rows[j]}"
        [[ "$g2" == "$grp" ]] || break
        j=$((j + 1))
      done
    fi
    time_rows "$(unit_runs "$ev" "$i" "$j")" "$i" "$j" "$@"
    if ((j - i > 1)); then
      if ((gpar == 1)); then
        echo "  group ${grp##*:} (parallel):"
      else
        echo "  group ${grp##*:} (piped):"
      fi
    fi
    parts=()
    unit_at="" part_us=-1
    for ((k = i; k < j; k++)); do
      IFS=$'\037' read -r cfg _ name _ kind val g2 _ <<<"${rows[k]}"
      ex=0
      shipped=0
      excluded_here "$ev" "$name" "$g2" && ex=1
      shipped_here "$cfg" "$name" "$g2" && shipped=1
      lenient=$((ex || shipped))
      ((standards_only)) && lenient=0
      judge_entry "$k" "$name" "$ev" "$lenient"
      if ((ex || shipped)); then
        if ((ex)); then
          echo "    outside the total: lefthook.yml exclude_tags skips it here"
        else
          echo "    outside the total: shipped plugin hook (not loaded by root lefthook.yml)"
        fi
        if ((counted)) && [[ "$cfg" == plugins/* || ("$cfg" == remote:* && "$standards_only" == 1) ]]; then
          judge_shipped "$name" "$(median <"$fx/.git/m$k.us")" "$i" "$j" "$k"
        fi
      elif [[ -n "${exempt[$name]:-}" && "$size_now" == "$size_max" ]]; then
        ((counted)) && echo "    outside the total: exempt from the hook budget (scripts/git-hook-budget-exempt.txt)"
      elif ((counted)); then
        parts+=("$k")
        us="$(median <"$fx/.git/m$k.us")"
        if ((us > part_us)); then
          part_us=$us unit_at=$(entry_file "$cfg" "$ev" "$kind" "$val")
        fi
      fi
    done
    if ((${#parts[@]})); then
      parallel=$((gpar == 1 && j - i > 1))
      unit_us="$(unit_time "$parallel" "${parts[@]}")" || exit 2
      unit_name=$name
      if ((j - i > 1)); then
        unit_name="group ${grp##*:}"
        printf '  %-48s %9s  %7s\n' "$unit_name total" "$(secs "$unit_us")" "$(in_s "$unit_us")"
      fi
      lane="${top_grp:-$grp}"
      total_entries+=("$lane"$'\037'"$unit_us")
      ((unit_us > slow_us)) && slow_us=$unit_us && slow=$unit_name && slow_at=$unit_at
      units+=("$i"$'\037'"$j"$'\037'"$parallel"$'\037'"$unit_us"$'\037'"$unit_at"$'\037'"$(unit_outcome "$i" "$j")"$'\037'"${parts[*]}"$'\037'"$unit_name"$'\037'"$lane")
    fi
    i=$j
  done
  if ((${#total_entries[@]})); then
    total="$(sum_or_longest "$ev" "${total_entries[@]}")"
    sum_total="$(sum_entries "${total_entries[@]}")"
  fi
  time_again "$@"
  if [[ -z "$slow" ]]; then
    echo "  no entry ran"
    return
  fi
  if ((total > limit_us)) && ! report_only "$ev" && [[ -z "$tracer" || "$tracer" == 0 ]]; then
    time_total_again "$@"
  fi
  printf '  %-48s %9s  %7s\n' total "$(secs "$total")" "$(in_s "$total")"
  awk -v t="$sum_total" -v d="$desk_ms" -v ref="$ratio" -v l="$limit_us" -v ev="$ev" -v ci="${GITHUB_ACTIONS:-}" 'BEGIN {
    hooks = t / 1000 / d
    printf "  reference ratio %.2f; scaled budget %.3f s; hooks ratio %.2f (sum of entries %.3f s / desk total %d ms)\n", ref, l / 1e6, hooks, t / 1e6, d
    if (ci == "true" && (hooks > ref * 1.3 || ref > hooks * 1.3))
      printf "::warning title=git-hook reference drift::%s hooks ratio %.2f and reference ratio %.2f differ by more than 30%%; the reference may not track what the hooks pay.\n", ev, hooks, ref
  }'
  if [[ -n "$tracer" && "$tracer" != 0 ]]; then
    echo "  not judged: a tracer (pid $tracer) slows every syscall"
  elif ((total > limit_us)); then
    if report_only "$ev"; then
      reported=1
      echo "NOTICE: $ev took $(secs "$total"), over its scaled budget of $(secs "$limit_us") ($budget_ms ms x reference ratio $(awk -v r="$ratio" 'BEGIN { printf "%.2f", r }')); slowest entry: $slow at $(secs "$slow_us") ($slow_at) (report mode; see lib/references/check-placement.md)."
    else
      over=1
      echo >&2 "FAIL: $ev took $(secs "$total"), over its scaled budget of $(secs "$limit_us") ($budget_ms ms x reference ratio $(awk -v r="$ratio" 'BEGIN { printf "%.2f", r }')); slowest entry: $slow at $(secs "$slow_us") ($slow_at). Fix: $speed_up $still_over $not_a_fix"
    fi
  fi
}

echo "S, one no-op bash -c : spawn, median of 21: $(awk -v us="$S" 'BEGIN { printf "%.2f ms", us / 1e3 }')"
echo "$ref_line"
pp_remote="$(git -C "$ROOT" remote get-url origin 2>/dev/null || echo https://example.invalid/repo.git)"
p() { git -C "$pp/repo" -c user.name=fixture -c user.email=fixture@noreply.github.com -c commit.gpgsign=false "$@"; }
head_sha="$(git -C "$ROOT" rev-parse HEAD)" || exit 2
git clone -q --shared --no-checkout -c commit.gpgsign=false "$ROOT" "$pp/repo" && p checkout -q --detach "$head_sha" || exit 2
p remote set-url origin "$pp_remote" || exit 2
if [[ -n "$std_dir" ]]; then
  link_remote_dir "$pp/repo/.git/info/lefthook-remotes/standards" "$std_dir" || {
    echo "GIT HOOK TIME BUDGET: could not link standards remote $std_dir into the push clone." >&2
    exit 2
  }
fi
p remote set-url origin "$pp_remote" && p update-ref refs/remotes/origin/main "$head_sha" && p symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main || exit 2
size_max=0
for n in $sizes; do ((n > size_max)) && size_max=$n; done
for n in $sizes; do
  size_now=$n
  write_fixture "$fx" "$n"
  g add -A && g update-index --chmod=+x src/one.sh src/two.sh src/shell-tool || exit 2
  time_hook pre-commit "staged fixture files of $n lines each" "$fx"
  p checkout -q --detach "$head_sha" || exit 2
  write_fixture "$pp/repo/hook-budget-fixture" "$n"
  p add hook-budget-fixture || exit 2
  if [[ -f "$pp/repo/scripts/pre-push-branch-checks.sh" && ! -L "$pp/repo/scripts/pre-push-branch-checks.sh" ]]; then
    printf '# hook budget fixture\n' >>"$pp/repo/scripts/pre-push-branch-checks.sh" && p add scripts/pre-push-branch-checks.sh || exit 2
  fi
  p commit -q -m "hook budget fixture, $n lines a file" || exit 2
  time_hook pre-push "one commit of fixture files of $n lines each past HEAD of the real checkout, as a new branch" "$pp/repo" origin "$pp_remote"
done

echo
if ((over)); then
  exit 1
fi
if ((reported)); then
  echo "GIT HOOK TIME BUDGET: enforced hooks are within budget; pre-commit exceeded its budget (report mode)."
else
  echo "GIT HOOK TIME BUDGET: every hook is within its budget."
fi
