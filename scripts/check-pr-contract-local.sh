#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2

usage() {
  cat <<'EOF'
Validate a pull request title and body locally against deterministic CI PR-contract checks.

  scripts/check-pr-contract-local.sh --title <title> (--body-file <path> | --body <text>)
                                     [--base <ref>] [--check-files]
                                     [--allow-unmarked-follow-ups]
                                     [--standards-dir <dir>] [--help]

Checks run:
  1. Cached standards/components/pr-convention-policy/pr-convention-policy.mjs
  2. plugins/source-control/skills/pull-request/scripts/check-body-sections.sh --contract
  3. scripts/ci-squash-header-lines.sh
  4. scripts/ci-follow-ups-marker.sh
  5. --check-files: every path changed in <base>...HEAD appears in the PR body

Exit 0 when clean (stdout), 1 on findings (stderr), 2 on usage or environment error (stderr).
EOF
}

die_env() {
  printf 'check-pr-contract-local: %s\n' "$1" >&2
  exit 2
}

title=""
title_set=0
body=""
body_set=0
body_file=""
base="origin/main"
check_files=0
fail_follow_ups="true"
std_override=""

while (($#)); do
  case "$1" in
    --title)
      [[ $# -ge 2 ]] || die_env "--title requires a value"
      title="$2"
      title_set=1
      shift 2
      ;;
    --title=*)
      title="${1#--title=}"
      title_set=1
      shift
      ;;
    --body)
      [[ $# -ge 2 ]] || die_env "--body requires a value"
      body="$2"
      body_set=1
      shift 2
      ;;
    --body=*)
      body="${1#--body=}"
      body_set=1
      shift
      ;;
    --body-file)
      [[ $# -ge 2 && -n "$2" ]] || die_env "--body-file requires a path"
      body_file="$2"
      shift 2
      ;;
    --body-file=*)
      body_file="${1#--body-file=}"
      [[ -n "$body_file" ]] || die_env "--body-file requires a path"
      shift
      ;;
    --base)
      [[ $# -ge 2 && -n "$2" ]] || die_env "--base requires a ref"
      base="$2"
      shift 2
      ;;
    --base=*)
      base="${1#--base=}"
      [[ -n "$base" ]] || die_env "--base requires a ref"
      shift
      ;;
    --check-files)
      check_files=1
      shift
      ;;
    --allow-unmarked-follow-ups)
      fail_follow_ups="false"
      shift
      ;;
    --fail-on-unmarked-follow-ups)
      fail_follow_ups="true"
      shift
      ;;
    --standards-dir)
      [[ $# -ge 2 && -n "$2" ]] || die_env "--standards-dir requires a directory"
      std_override="$2"
      shift 2
      ;;
    --standards-dir=*)
      std_override="${1#--standards-dir=}"
      [[ -n "$std_override" ]] || die_env "--standards-dir requires a directory"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die_env "unknown option: $1 (use --help)"
      ;;
  esac
done

((title_set)) || die_env "--title is required (use --help)"
if [[ -n "$body_file" ]]; then
  if [[ "$body_file" == "-" ]]; then
    body="$(cat)"
  else
    [[ -r "$body_file" ]] || die_env "cannot read --body-file: $body_file"
    body="$(cat "$body_file")"
  fi
  body_set=1
fi
((body_set)) || die_env "--body or --body-file is required (use --help)"

command -v node >/dev/null 2>&1 || die_env "node is required on PATH"

policy_rel="components/pr-convention-policy/pr-convention-policy.mjs"
if [[ -n "$std_override" ]]; then
  std_dir="$std_override"
else
  std_dir="$(standards_cache::dir "$ROOT" "$policy_rel" 2>/dev/null || true)"
fi
[[ -n "$std_dir" && -f "$std_dir/$policy_rel" ]] ||
  die_env "cached $policy_rel not found; set STANDARDS_DIR or --standards-dir"

failed=0
checks_run=0

# 1. Standards PR convention policy (zero-dep fast path on default bundled policy.json).
checks_run=$((checks_run + 1))
rc=0
out="$(node "$std_dir/$policy_rel" --title "$title" --body "$body" 2>&1)" || rc=$?
if ((rc == 2)); then
  die_env "pr-convention-policy failed to run: $out"
elif ((rc != 0)); then
  printf '[pr-convention-policy]\n%s\n' "$out" >&2
  failed=1
fi

# 2. Repo-configured PR body sections & linkage contract.
sections_script="$ROOT/plugins/source-control/skills/pull-request/scripts/check-body-sections.sh"
if [[ -f "$sections_script" ]]; then
  checks_run=$((checks_run + 1))
  rc=0
  out="$(cd "$ROOT" && printf '%s' "$body" | bash "$sections_script" --contract 2>&1)" || rc=$?
  if ((rc == 2)); then
    die_env "check-body-sections.sh failed to run: $out"
  elif ((rc != 0)); then
    printf '[check-body-sections]\n%s\n' "$out" >&2
    failed=1
  fi
fi

# 3. Squash header line guard (no 72-col wrapped line starting with 'committer ').
squash_script="$ROOT/scripts/ci-squash-header-lines.sh"
if [[ -f "$squash_script" ]]; then
  checks_run=$((checks_run + 1))
  rc=0
  out="$(TEXT="$body" bash "$squash_script" 2>&1)" || rc=$?
  if ((rc != 0)); then
    printf '[ci-squash-header-lines]\n%s\n' "$out" >&2
    failed=1
  fi
fi

# 4. Follow-ups advisory marker guard.
followups_script="$ROOT/scripts/ci-follow-ups-marker.sh"
if [[ -f "$followups_script" ]]; then
  checks_run=$((checks_run + 1))
  rc=0
  out="$(PR_BODY="$body" FAIL_ON_UNMARKED_FOLLOW_UPS="$fail_follow_ups" bash "$followups_script" 2>&1)" || rc=$?
  if ((rc != 0)); then
    printf '[ci-follow-ups-marker]\n%s\n' "$out" >&2
    failed=1
  fi
fi

# 5. Optional changed-file-list completeness verification against <base>...HEAD.
if ((check_files)); then
  checks_run=$((checks_run + 1))
  mb="$(git -C "$ROOT" merge-base "$base" HEAD 2>/dev/null)" ||
    die_env "cannot compute merge-base of '$base' and HEAD for --check-files"
  mapfile -t diff_files < <(git -C "$ROOT" diff --name-only "$mb"...HEAD 2>/dev/null)
  missing=()
  for f in ${diff_files[@]+"${diff_files[@]}"}; do
    [[ -n "$f" ]] || continue
    if ! grep -qF -- "$f" <<<"$body"; then
      missing+=("$f")
    fi
  done
  if ((${#missing[@]} > 0)); then
    {
      printf '[check-files] %d changed file(s) missing from PR body:\n' "${#missing[@]}"
      for f in "${missing[@]}"; do
        printf '  MISSING CHANGED FILE IN PR BODY: %s\n' "$f"
      done
    } >&2
    failed=1
  fi
fi

if ((failed)); then
  exit 1
fi
printf 'PR CONTRACT LOCAL: %d check(s) passed.\n' "$checks_run"
exit 0
