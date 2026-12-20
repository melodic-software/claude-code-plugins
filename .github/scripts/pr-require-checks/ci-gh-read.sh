# shellcheck shell=bash

gh_read() {
  local pool=core deadline err out now until wait at held attempt=1 waited=
  ! declare -F api_budget_pool >/dev/null || pool=$(api_budget_pool api "$@")
  deadline=$(cat "$RUNNER_TEMP/gh-read.deadline")
  err=$(mktemp)
  while :; do
    if out=$(gh api "$@" 2>"$err"); then
      cat "$err" >&2
      rm -f "$err"
      [[ -z "$out" ]] || printf '%s\n' "$out"
      return 0
    fi
    cat "$err" >&2
    if grep -qE '(^|[^0-9])HTTP 304([^0-9]|$)' "$err"; then
      rm -f "$err"
      return 3
    fi
    until=
    ! declare -F api_budget_stop_until >/dev/null || until=$(api_budget_stop_until "$pool")
    if grep -qE '(^|[^0-9])HTTP 4[0-9]{2}([^0-9]|$)' "$err" &&
      ! grep -qiE 'rate limit|RATE_LIMITED|abuse detection|HTTP 429' "$err"; then
      rm -f "$err"
      return 1
    fi
    if [[ "$attempt" -ge 3 ]]; then
      if [[ $until =~ ^[0-9]+$ ]] && ! api_budget_guessed "$until"; then
        at=$(jq -rn --argjson t "$until" '$t | todate')
        if held=$(api_budget_server_status "$pool" "$until" 2>/dev/null); then
          echo "::error title=GitHub server error::GitHub answered HTTP $held with a Retry-After, which holds 'gh api $*' until $at, and this read has made its 3 sends; a re-run after $at is needed." >&9
        else
          echo "::error::GitHub's $pool API rate limit blocks 'gh api $*' until $at, and this read has made its 3 sends; a re-run after $at is needed." >&9
        fi
      fi
      rm -f "$err"
      return 1
    fi
    attempt=$((attempt + 1))
    now=$(date +%s)
    if [[ -z "$until" ]]; then
      wait=$((RANDOM % ((5 << (attempt - 2)) + 1)))
      if [[ $((now + wait)) -gt "$deadline" ]]; then
        rm -f "$err"
        return 1
      fi
      sleep "$wait"
      continue
    fi
    if [[ -n "$waited" ]] || ! [[ $until =~ ^[0-9]+$ ]] || api_budget_guessed "$until"; then
      rm -f "$err"
      return 1
    fi
    wait=$((until - now + 1))
    if [[ $((now + wait)) -gt "$deadline" ]]; then
      at=$(jq -rn --argjson t "$until" '$t | todate')
      if held=$(api_budget_server_status "$pool" "$until" 2>/dev/null); then
        echo "::error title=GitHub server error::GitHub answered HTTP $held with a Retry-After, which holds 'gh api $*' until $at, past the $(jq -rn --argjson t "$deadline" '$t | todate') ci-status can wait to inside its timeout; a re-run after $at is needed." >&9
      else
        echo "::error::GitHub's $pool API rate limit blocks 'gh api $*' until $at, past the $(jq -rn --argjson t "$deadline" '$t | todate') ci-status can wait to inside its timeout; a re-run after $at is needed." >&9
      fi
      rm -f "$err"
      return 1
    fi
    if held=$(api_budget_server_status "$pool" "$until" 2>/dev/null); then
      echo "::notice title=GitHub server error::'gh api $*' is held by GitHub's Retry-After on HTTP $held; waiting ${wait}s for it to pass, then reading again." >&9
    else
      echo "::notice::'gh api $*' is rate limited ($pool); waiting ${wait}s for the reset, then reading again." >&9
    fi
    sleep "$wait"
    waited=1
  done
}

pr_read() {
  local file out
  file=$(pr_read_file "$@") || file=
  if [[ -n "$file" && -f "$file" ]]; then
    cat "$file"
    return 0
  fi
  out=$(gh_read "$@") || return 1
  [[ -z "$file" ]] || pr_read_put "$out" "$@"
  [[ -z "$out" ]] || printf '%s\n' "$out"
}

pr_read_file() {
  local dir=${RUNNER_TEMP:-}/pr-reads
  if [[ -z "${RUNNER_TEMP:-}" ]] || ! mkdir -p "$dir" 2>/dev/null; then
    return 1
  fi
  printf '%s/%s\n' "$dir" "$(printf '%s\0' "$@" | sha256sum | cut -c1-40)"
}

pr_read_put() {
  local out=$1 file
  shift
  file=$(pr_read_file "$@") || return 0
  if ! { [[ -z "$out" ]] || printf '%s\n' "$out"; } >"$file.$$" 2>/dev/null || ! mv -f "$file.$$" "$file" 2>/dev/null; then
    rm -f "$file.$$"
  fi
  return 0
}

pr_read_forget() {
  [[ -z "${RUNNER_TEMP:-}" ]] || rm -rf "$RUNNER_TEMP/pr-reads"
}

trusted_list() {
  [[ -n "${STANDARDS_DIR:-}" ]] || return 1
  printf '%s\n' "$STANDARDS_DIR/components/trusted-actors/trusted-actors.json"
}

baseline_only() {
  # shellcheck disable=SC2016 # JavaScript, not shell
  node --input-type=module -e 'import { readFileSync } from "node:fs";
    import { pathToFileURL } from "node:url";
    const [user, files, appId, baselineFile, module] = process.argv.slice(1);
    const { baselineOnly } = await import(pathToFileURL(module).href);
    const paths = readFileSync(files, "utf8").split("\n").filter(Boolean).flatMap((line) => JSON.parse(line).filter((path) => typeof path === "string"));
    console.log(typeof baselineOnly === "function" && baselineOnly(JSON.parse(readFileSync(user, "utf8")), paths, appId, baselineFile) === true);' \
    "$1" "$2" "${LANES_APP_ID:-}" "$3" "${BASE_CONFIG:-}/.github/scripts/pr-merge/merge-holds.mjs"
}

ci_gh_read_install_runner() {
  local dir="$1" job_seconds="$2" margin="$3" helper_file="$4" budget_file="${5:-}"
  echo $(($(date +%s) + job_seconds - margin)) >"$dir/gh-read.deadline"
  {
    echo 'exec 9>&2'
    printf '. %q\n' "$helper_file"
    if [[ -n "$budget_file" ]]; then
      printf '. %q\n' "$budget_file"
      echo '! declare -F api_budget_wrap_gh >/dev/null || api_budget_wrap_gh github-token'
    fi
  } >"$dir/gh-read.sh"
}
