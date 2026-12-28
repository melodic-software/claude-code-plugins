#!/usr/bin/env bash
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
pass=0
fail=0
skip=0
ok() {
  echo "ok: $1"
  pass=$((pass + 1))
}
bad() {
  echo "FAIL: $1"
  fail=$((fail + 1))
}

declare -A PARTS=([main]="ab e live" [page]="page" ["ui-c"]="c" ["ui-c-listen"]="c_listen" ["ui-c-ledger"]="c_ledger" [journey]="journey")
declare -A CHECKS=([ab]=98 [c]=176 [c_listen]=21 [c_ledger]=10 [e]=30 [journey]=237 [live]=18 [page]=138)
part=main
case "$#:${1:-}" in
  0:) ;;
  2:--part) part=$2 ;;
  *)
    echo "usage: surface-checks.sh [--part ${!PARTS[*]} all]" >&2
    exit 2
    ;;
esac
if [[ "$part" == all ]]; then
  groups=""
  for p in "${!PARTS[@]}"; do groups+=" ${PARTS[$p]}"; done
elif [[ -n "${PARTS[$part]+x}" ]]; then
  groups=${PARTS[$part]}
else
  echo "surface-checks.sh: no part '$part'; the parts are ${!PARTS[*]} and all" >&2
  exit 2
fi

cd "$here" || exit 1
if [[ "$part" == main || "$part" == all ]]; then
  files=()
  for f in interview_server.py interview_store.py interview_lookup.py interview_responses.py interview_state.py file_replace.py round.py round.sh watch.sh wake.sh index.html exporters.py schema.py schema/*.schema.json tests/*.js; do
    [[ -f "$f" ]] && files+=("$f")
  done

  names=""
  for p in "$root"/plugins/*/; do
    p=${p%/}
    names="${names:+$names|}${p##*/}"
  done
  hits=$(grep -nE "(^|[^a-z0-9{;-])($names):[a-z-]+" "${files[@]}" |
    grep -vE '^exporters\.py:[0-9]+:ARBITER_(PLAN|DESIGN) = "\*\*arbiter: /planning:(plan|design)\*\*"$' |
    grep -vE '^round\.py:[0-9]+:    "/planning:wayfind chart can map what is left\."$' |
    grep -vE '^(index\.html|tests/ui_c\.js):[0-9]+:.*planning:plan changed your answer')
  if [[ -z "$hits" ]]; then ok "AC35: no skill token in ${#files[@]} files"; else bad "AC35: skill tokens: $hits"; fi

  hits=""
  for u in "${USER:-}" "${USERNAME:-}" "$(whoami 2>/dev/null)"; do
    u=${u##*\\}
    [[ "${#u}" -ge 3 ]] || continue
    h=$(grep -niwF -- "$u" "${files[@]}")
    hits="$hits$h"
  done
  if [[ -z "$hits" ]]; then ok "AC34: no user name"; else bad "AC34: user name found: $hits"; fi
  hits=$(grep -nE '/[U]sers/|[Cc]:[\\/]+[U]sers|/[h]ome/' "${files[@]}")
  if [[ -z "$hits" ]]; then ok "AC34: no home path"; else bad "AC34: home path found: $hits"; fi
  hits=$(grep -noE '(127\.0\.0\.1|localhost):[0-9]+|--port[ =][0-9]+|PORT=[0-9]+' "${files[@]}" |
    grep -vE '[:= ]0$')
  if [[ -z "$hits" ]]; then ok "AC34: no port but 0"; else bad "AC34: hardcoded port: $hits"; fi

  if [[ -x "$root/node_modules/.bin/htmlhint" ]]; then
    if out=$("$root/node_modules/.bin/htmlhint" index.html 2>&1); then ok "htmlhint index.html"; else bad "htmlhint: $out"; fi
  else
    echo "SKIP: 1 check not run (htmlhint not installed)"
    skip=$((skip + 1))
  fi
fi

results() {
  grep -m1 'PASS\|FAIL\|ERROR' "$1" | awk '{ gsub(/\\n/, "\n"); print }' |
    sed 's/^.*"PASS/PASS/; s/^.*"FAIL/FAIL/; s/^.*"ERROR/ERROR/; s/"$//' | grep -E '^(PASS|FAIL|ERROR) '
}

grade() {
  local n=0 line
  while IFS= read -r line; do
    n=$((n + 1))
    case "$line" in
      PASS\ *) ok "$1: ${line#PASS }" ;;
      *) bad "$1: $line" ;;
    esac
  done < <(results "$2")
  [[ "$n" -gt 0 ]] || bad "$1: no results ($(head -c 400 "$2"))"
  echo "$1: $n checks in $(cat "$2.secs" 2>/dev/null || echo '?')s"
}

if command -v playwright-cli >/dev/null 2>&1; then # prereq-ok: test-only, run by the surface-*.test.sh suites
  if ! tmp=$(mktemp -d "${TMPDIR:-/tmp}/iv-surface.XXXXXX") || [[ ! -d "$tmp" ]]; then
    echo "FAIL: mktemp gave no scratch dir"
    exit 1
  fi
  d="$tmp/d3"
  c="$tmp/c3"
  e="$tmp/e3"
  j="$tmp/journey"
  g="$tmp/g3"
  session="iv-$$"
  mkdir "$tmp/b"
  pw() { (cd "$tmp" && TMPDIR="$tmp/b" playwright-cli -s="$session" "$@"); } # prereq-ok: test-only, run by the surface-*.test.sh suites
  finish() {
    pw close >/dev/null 2>&1
    for env_file in "$tmp"/*/.interview-session.env; do
      [[ ! -f "$env_file" ]] || bash "$here/round.sh" --dir "${env_file%/*}" stop >/dev/null 2>&1
    done
    case "$tmp" in
      */iv-surface.*) rm -rf -- "$tmp" ;;
      *) ;;
    esac
  }
  trap finish EXIT
  trap 'exit 1' HUP INT TERM
  script_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s' "$1"; fi; }
  py=$(command -v python3 || command -v python)
  unhandled() { "$py" "$here/round.py" --dir "${1:-$c}" status | sed -n 's/^ *#\([0-9][0-9]*\) .*/\1/p' | tr '\n' ' '; }
  rapply() {
    printf '%s' "$3" >"$2"
    bash "$here/round.sh" --dir "$1" apply --file "$2"
  }
  apply_op() { rapply "$1" "$1/ops/$2.json" "$3" >/dev/null || bad "$4"; }
  drain() {
    local s
    read -r -a s <<<"$(unhandled "$1")"
    [[ "${#s[@]}" -eq 0 ]] || bash "$here/round.sh" --dir "$1" handle --seq "${s[@]}" >/dev/null
  }
  port_of() { sed -n 's/^PORT=//p' "$1/.interview-session.env" | tr -d '\r'; }
  serve() {
    bash "$here/round.sh" --dir "$1" ensure-running --port 0 >/dev/null
    port_of "$1"
  }
  leave_and_stop() {
    pw goto about:blank >/dev/null 2>&1
    bash "$here/round.sh" --dir "$1" stop >/dev/null 2>&1
  }
  run_code() {
    local start=$SECONDS
    pw run-code --filename "$(script_path "$1")" >"$2" 2>&1
    echo "$((SECONDS - start))" >"$2.secs"
  }
  page_script() {
    printf 'async page => { const prelude =\n'
    cat tests/prelude.js
    printf '; return (\n'
    cat "tests/$1.js"
    printf ')(page); }\n'
  }
  run_ui() {
    local test=$1 ui_port=$2 stem=$3 phase=${4:-}
    page_script "$test" | sed "s/__PORT__/$ui_port/; s/__PHASE__/$phase/" >"$tmp/$stem.js"
    run_code "$tmp/$stem.js" "$tmp/$stem.out"
  }
  if [[ "$part" == journey || "$part" == main || "$part" == page ]]; then
    opened=$(PLAYWRIGHT_MCP_TIMEOUT_SETTLE=0 pw open 2>&1)
  else
    opened=$(pw open 2>&1)
  fi || {
    echo "FAIL: playwright-cli could not open a browser: $opened"
    exit 1
  }

  group_ab() {
    mkdir -p "$d"
    cp tests/fixtures/questions.json tests/fixtures/responses.json "$d/"
    bash "$here/round.sh" --dir "$d" add-round --file tests/round-d3.json --round 4 >/dev/null
    port=$(serve "$d")
    run_ui ui_a "$port" ui_a
    rapply "$d" "$tmp/ab-n2.json" '{"ops": [{"op": "revise", "id": "N2", "rec": "Yes. Changed by Claude after you started.", "affects": "none", "keepAlternatives": true, "force": true}]}' >/dev/null
    run_ui ui_b "$port" ui_b
    grade ui_a "$tmp/ui_a.out"
    grade ui_b "$tmp/ui_b.out"
  }

  group_c() {
    repo="$tmp/repo"
    mkdir -p "$c" "$repo/docs/conventions"
    git init -q "$repo"
    cp tests/fixtures/ui_c/questions.json tests/fixtures/ui_c/responses.json tests/fixtures/ui_c/settings.json "$c/"
    cp tests/fixtures/ui_c/planning.yaml "$repo/docs/conventions/planning.yaml"
    mkdir -p "$c/images" "$c/diagrams"
    printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=' |
      base64 -d >"$c/images/flow.png"
    printf '%s' '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 40"><text x="10" y="25">filemark</text></svg>' \
      >"$c/diagrams/flow.svg"
    rapply "$c" "$tmp/c-archive-x1.json" '{"ops": [{"op": "archive", "ids": ["X1"], "why": "The old path left the plan"}]}' >/dev/null
    rapply "$c" "$tmp/c-archive-d0.json" '{"ops": [{"op": "archive", "ids": ["D0"], "why": "The old path left the plan"}]}' >/dev/null
    CLAUDE_PROJECT_DIR="$repo" bash "$here/round.sh" --dir "$c" ensure-running --port 0 --emoji-markers true \
      --user-settings tests/fixtures/ui_c/user-settings.json >/dev/null
    cport=$(port_of "$c")
    run_ui ui_c "$cport" ui_c1 1
    rapply "$c" "$tmp/c-revise-a2.json" '{"ops": [{"op": "revise", "id": "A2", "rec": "Yes, batch two, changed by Claude.", "affects": "none", "keepAlternatives": true, "force": true}]}' >/dev/null
    rapply "$c" "$tmp/c-revise-q1.json" '{"ops": [{"op": "revise", "id": "Q1", "commits": ["Uses a private cache", "Runs on every commit"], "force": true}]}' >/dev/null
    rapply "$c" "$tmp/c-revise-p2.json" '{"ops": [{"op": "revise", "id": "P2", "alternatives": ["a:No", "c:Never"], "force": true}]}' >/dev/null
    rapply "$c" "$tmp/c-revise-p1.json" '{"ops": [{"op": "revise", "id": "P1", "rec": "Yes, the upstream step, revised.", "affects": "none", "keepAlternatives": true, "force": true}]}' >/dev/null
    rapply "$c" "$tmp/revising.json" '{"ops": [{"op": "revising-by-claude", "ids": ["Q3"], "why": "auditing the cache choice"}]}' >/dev/null 2>&1
    bash "$here/round.sh" --dir "$c" ensure-running --emoji-markers false >/dev/null
    run_ui ui_c "$cport" ui_c2 2
    drain "$c"
    (
      for _ in $(seq 1 40); do
        read -r -a late <<<"$(unhandled)"
        if [[ "${#late[@]}" -gt 0 ]]; then
          sleep 2
          "$py" "$here/round.py" --dir "$c" handle --seq "${late[@]}"
          break
        fi
        sleep 0.5
      done
    ) >/dev/null 2>&1 &
    handler=$!
    run_ui ui_c "$cport" ui_c3 3
    wait "$handler" 2>/dev/null
    for n in 1 2 3; do grade "ui_c.$n" "$tmp/ui_c$n.out"; done
  }

  group_c_listen() {
    mkdir -p "$e"
    cp tests/fixtures/ui_d/questions.json tests/fixtures/ui_d/responses.json "$e/"
    eport=$(serve "$e")
    run_ui ui_c "$eport" ui_c4 4
    for r in interview-3:3 design-1:1; do
      bash "$here/round.sh" --dir "$e" add-round --file "tests/fixtures/ui_d/round-${r%:*}.json" --round "${r#*:}" >/dev/null ||
        bad "ui_c.5: add-round ${r%:*} refused"
    done
    run_ui ui_c "$eport" ui_c5 5

    f="$tmp/f3"
    mkdir -p "$f"
    cp tests/fixtures/ui_d/questions.json "$f/"
    fport=$(serve "$f")
    (
      for _ in $(seq 1 120); do
        if grep -q '"watcher": *"w1"' <<<"$(curl -fs "http://127.0.0.1:$fport/api/state")"; then
          sleep 4
          read -r -a late <<<"$(unhandled "$f")"
          [[ "${#late[@]}" -gt 0 ]] && "$py" "$here/round.py" --dir "$f" handle --seq "${late[@]}"
          break
        fi
        sleep 0.5
      done
    ) >/dev/null 2>&1 &
    handler=$!
    run_ui ui_c "$fport" ui_c6 6
    wait "$handler" 2>/dev/null
    leave_and_stop "$f"
    for n in 4 5 6; do grade "ui_c.$n" "$tmp/ui_c$n.out"; done
  }

  group_c_ledger() {
    sd="$tmp/s3"
    mkdir -p "$sd"
    cp tests/fixtures/ui_d/questions.json "$sd/"
    sport=$(serve "$sd")
    run_ui ui_c "$sport" ui_c7 7
    drain "$sd"
    printf '%s' '{"id": "D2", "group": "base", "stage": "interview", "short": "Again", "title": "Should the step run now?", "recommendation": "Yes.", "dependsOn": [], "commits": [], "alternatives": [{"key": "a", "text": "No"}, {"key": "b", "text": "Later"}]}' >"$tmp/s3-d2.json"
    bash "$here/round.sh" --dir "$sd" add --file "$tmp/s3-d2.json" --supersedes D1 >/dev/null || bad "ui_c.8: add --supersedes D1 refused"
    bash "$here/round.sh" --dir "$sd" export-ledger --out "$tmp/s3-ledger.md" >/dev/null || bad "ui_c.8: export-ledger refused"
    ledger=$("$py" -c 'import json, sys
rows = [l.split(" | ") for l in open(sys.argv[1], encoding="utf-8") if l.startswith("- Q") and " | " in l]
live = [r for r in rows if r[1] != "withdrawn"]
print(json.dumps({"live": len(live), "answered": sum(r[1] == "answered" for r in live), **{r[4].split("]")[0].lstrip("["): r[1] for r in rows}}))' "$tmp/s3-ledger.md")
    page_script ui_c | sed "s/__PORT__/$sport/; s/__PHASE__/8/; s/__LEDGER__/$ledger/" >"$tmp/ui_c8.js"
    run_code "$tmp/ui_c8.js" "$tmp/ui_c8.out"
    leave_and_stop "$sd"

    for n in 9 10; do
      x="$tmp/x$n"
      mkdir -p "$x"
      cp "tests/fixtures/ui_f/questions-$n.json" "$x/questions.json"
      xport=$(serve "$x")
      rapply "$x" "$tmp/restate$n.json" '{"ops": [{"op": "restate", "sections": {"goal": "Ship the build step."}}]}' >/dev/null || bad "ui_c.$n: restate refused"
      run_ui ui_c "$xport" "ui_c$n" "$n"
      leave_and_stop "$x"
    done
    for n in 7 8 9 10; do grade "ui_c.$n" "$tmp/ui_c$n.out"; done
  }

  group_e() {
    mkdir -p "$g"
    cp tests/fixtures/ui_e/questions.json "$g/"
    gport=$(serve "$g")
    run_ui ui_e "$gport" ui_e
    leave_and_stop "$g"
    grade ui_e "$tmp/ui_e.out"
  }

  group_journey() {
    declare -A jms=() jcount=()
    jtime() {
      local t0=${EPOCHREALTIME:-} t1 rc
      "${@:2}"
      rc=$?
      t1=${EPOCHREALTIME:-}
      if [[ -n "$t0" && -n "$t1" ]]; then
        jms[$1]=$((${jms[$1]:-0} + (${t1/./} - ${t0/./}) / 1000))
        jcount[$1]=$((${jcount[$1]:-0} + 1))
      fi
      return "$rc"
    }
    mkdir -p "$j/ops"
    cp tests/fixtures/journey/questions.json tests/fixtures/journey/responses.json "$j/"
    printf '%s' '{"readingWindow": 5}' >"$j/settings.json"
    jtime setup bash "$here/round.sh" --dir "$j" add-round --file tests/fixtures/journey/round1.json --round 1 >/dev/null
    jtime setup bash "$here/round.sh" --dir "$j" ensure-running --port 0 >/dev/null
    jport=$(port_of "$j")
    jhandle() {
      local s
      read -r -a s <<<"$(unhandled "$j")"
      [[ "${#s[@]}" -eq 0 ]] || jtime handle "$py" -m round --dir "$j" handle --seq "${s[@]}" >/dev/null
    }
    japply() {
      printf '%s' "$2" >"$j/ops/$1.json"
      jtime apply "$py" -m round --dir "$j" apply --file "$j/ops/$1.json" >/dev/null || bad "journey: ops $1 refused"
    }
    jrun() { run_ui ui_journey "$jport" "uj$1" "$1"; }
    jrun 1
    jhandle
    japply a '{"ops": [{"op": "reply", "id": "Q4", "text": "Slow means over five minutes per run."}, {"op": "context", "percent": 78, "zone": "amber"}]}'
    japply b '{"ops": [{"op": "wait", "id": "Q3", "waitsOn": "the retry benchmark", "by": "claude"},
    {"op": "wait", "id": "Q5", "waitsOn": "whether the version must be pinned to the lock file or float with each new runner image release", "by": "user"},
    {"op": "set-status", "text": "Researching the retry benchmark for Q3"}]}'
    jrun 2
    read -r -a js <<<"$(unhandled "$j")"
    note=${js[${#js[@]} - 1]}
    [[ "${#js[@]}" -lt 2 ]] || bash "$here/round.sh" --dir "$j" handle --seq "${js[@]:0:${#js[@]}-1}" >/dev/null
    japply c '{"ops": [{"op": "activity", "text": "Added a retry note to Q1", "ids": ["Q1"]},
    {"op": "wait", "id": "Q3", "clear": true}, {"op": "set-status", "clear": true},
    {"op": "reply", "id": "Q3", "text": "The benchmark settles it: three retries."}]}'
    bash "$here/round.sh" --dir "$j" add-round --file tests/fixtures/journey/round2.json --round 2 >/dev/null
    japply d '{"ops": [{"op": "note-reply", "seq": '"$note"', "text": "Yes, on track."}]}'
    japply d2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Should the retry count stay at three?"}]}'
    jrun 3
    jhandle
    japply e '{"ops": [{"op": "confirm-commitments", "id": "Q2", "reason": "Confirmed in the terminal"},
    {"op": "record-terminal", "id": "Q4", "decision": "accept"},
    {"op": "confirm-commitments", "id": "Q4", "reason": "Said yes in the terminal"},
    {"op": "restate", "sections": {"goal": "Ship green builds to staging on their own.",
      "constraints": "Builds stop at ten minutes.", "planningOwned": "How the cache key is built."}}]}'
    japply e2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "One more thing: what should the cache key include?"}]}'
    jrun 4
    jhandle
    rapply "$j" "$j/ops/rev-q7.json" '{"ops": [{"op": "revise", "id": "Q7", "rec": "Yes, from the merged pull requests and their linked issues.", "affects": "none", "keepAlternatives": true, "force": true}]}' >/dev/null
    japply f '{"ops": [{"op": "restate", "sections": {"goal": "Ship green builds to staging, with the linked issues in the release notes.",
    "constraints": "Builds stop at ten minutes."}}]}'
    jrun 5
    jhandle
    long="on the runner image, whether a supercalifragilisticexpialidocious_unbroken_token_that_never_wraps_0123456789 is acceptable"
    long="$long; $long; $long; and whether the lock file wins over the runner image default for every job"
    japply g '{"ops": [{"op": "wait", "id": "Q5", "clear": true},
    {"op": "record-terminal", "id": "Q5", "decision": "own", "text": "Pin it to the lock file."},
    {"op": "record-terminal", "id": "Q7", "decision": "accept"},
    {"op": "wait", "id": "Q3", "waitsOn": "a second benchmark '"$long"'", "by": "claude"},
    {"op": "set-status", "text": "Running a second benchmark '"$long"'"},
    {"op": "group", "id": "g3", "title": "Release", "dependsOn": ["g2"]},
    {"op": "add", "question": {"id": "Q8_runner_image_cache_key_follow_up_0123456789", "group": "g1", "stage": "interview",
      "short": "Cache key follow-up", "title": "Should the cache key include the runner image?",
      "recommendation": "Yes.", "commits": [], "alternatives": [{"key": "a", "text": "No"}, {"key": "b", "text": "Only on main"}]}},
    {"op": "record-terminal", "id": "Q8_runner_image_cache_key_follow_up_0123456789", "decision": "accept"}]}'
    jrun 6
    japply h '{"ops": [{"op": "wait", "id": "Q3", "clear": true}, {"op": "set-status", "clear": true}]}'
    jrun 7
    japply i '{"ops": [{"op": "activity", "text": "Checked the cache key while you were looking"}]}'
    jrun 8
    japply j '{"ops": [{"op": "activity", "text": "Checked the cache key again while the tab was hidden"}, {"op": "note-reply", "text": "Still on track."}]}'
    japply j2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Still on track on your side?"}]}'
    jrun 9
    jrun 10
    japply k '{"ops": [{"op": "activity", "text": "Checked the cache key with the panel open"}, {"op": "note-reply", "text": "Nothing new yet."}]}'
    japply k2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Anything new on your side?"}]}'
    jrun 11
    jrun 12
    japply l '{"ops": [{"op": "activity", "text": "Checked the cache key after the page loaded hidden"}, {"op": "note-reply", "text": "Checking again."}]}'
    japply l2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Should I check again?"}]}'
    jrun 13
    jhandle
    japply m '{"ops": [{"op": "add", "question": {"id": "Q9", "group": "g1", "stage": "interview",
    "short": "Pattern scope", "title": "Which patterns count?", "recommendation": "Only the ones in the lock file.",
    "commits": [], "alternatives": [{"key": "a", "text": "All of them"}, {"key": "b", "text": "None"}]}}]}'
    japply m2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Q9 is new: which patterns count?"}]}'
    jrun 14
    read -r -a js <<<"$(unhandled "$j")"
    rapply "$j" "$j/ops/rev-q9.json" '{"ops": [{"op": "revise", "id": "Q9", "rec": "All of them, since the lock file lists none.", "alternatives": ["a:Only the ones in the lock file", "b:Whatever the config names"], "affects": "none", "seq": '"${js[${#js[@]} - 1]}"'}]}' >/dev/null
    jhandle
    japply m3 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Does that pattern scope work for you?"}]}'
    jrun 15
    japply n '{"ops": [{"op": "revise", "id": "Q6", "facts": "Compare Q1-Q3, Q6 and Q9 before deciding."},
    {"op": "add", "question": {"id": "Q10", "group": "g1", "stage": "interview", "short": "Cache scope", "title": "Which jobs share the cache?",
      "recommendation": "Only the jobs on the same runner image.", "commits": ["Shares one cache across jobs"], "alternatives": [{"key": "a", "text": "Every job"}, {"key": "b", "text": "None"}]}},
    {"op": "restate", "sections": {"goal": "Ship green builds to staging, with the linked issues in the release notes.",
      "constraints": "Builds stop at ten minutes and share one cache."}}]}'
    japply n2 '{"ops": [{"op": "note-reply", "needsAnswer": true, "text": "Anything else before the Brief?"}]}'
    local now=${EPOCHREALTIME:-} us wait=1
    us=${now#*.}
    [[ "$us" =~ ^[0-9]{6}$ && "$us" != 000000 ]] && wait=$(printf '0.%06d' "$((1000000 - 10#$us))")
    jtime sleep sleep "$wait"
    japply n3 '{"ops": [{"op": "note-reply", "text": "The restatement is posted."}]}'
    jrun 16
    jrun 17
    japply o '{"ops": [{"op": "set-status", "text": "Done: the Brief is written"},
    {"op": "finish", "brief": "docs/PLAN.md", "next": "Run the plan with the next step.", "text": "The interview is complete."},
    {"op": "context", "handoff": "Resume from docs/handoff.md in a fresh session."}]}'
    jrun 18
    jtime restart bash "$here/round.sh" --dir "$j" stop >/dev/null
    jrun 19
    jtime restart bash "$here/round.sh" --dir "$j" ensure-running --port 0 >/dev/null
    [[ "$(port_of "$j")" == "$jport" ]] || bad "journey: stop then ensure-running changed the port"
    jrun 20
    leave_and_stop "$j"
    for n in $(seq 1 20); do grade "ui_journey.$n" "$tmp/uj$n.out"; done
    local k line=""
    for k in setup apply handle sleep restart; do
      line+=" $k ${jms[$k]:-?}ms/${jcount[$k]:-0}"
    done
    echo "ui_journey.shell:$line"
  }

  group_live() {
    l="$tmp/live"
    mkdir -p "$l/ops"
    cp tests/fixtures/journey/questions.json tests/fixtures/journey/responses.json "$l/"
    bash "$here/round.sh" --dir "$l" add-round --file tests/fixtures/journey/round1.json --round 1 >/dev/null
    lport=$(serve "$l")
    lrun() { run_ui ui_live "$lport" "ul$1" "$1"; }
    lrun 1
    apply_op "$l" a '{"ops": [{"op": "reply", "id": "Q1", "text": "Narrowed.", "rec": "Yes, but only for tagged releases.", "why": "Pushes are too noisy.", "affects": "none", "keepAlternatives": true}]}' "live: reply op refused"
    lrun 2
    apply_op "$l" r1 '{"ops": [{"op": "revise", "id": "Q1", "rec": "Yes, every push on main and every tag.", "alternatives": ["a:Only on tags", "b:Only by hand"], "affects": "none", "force": true}]}' "live: revise refused"
    lrun 3
    apply_op "$l" b '{"ops": [{"op": "record-terminal", "id": "Q2", "decision": "accept"}]}' "live: record-terminal op refused"
    read -r -a ls <<<"$(unhandled "$l")"
    [[ "${#ls[@]}" -gt 0 ]] || bad "live: the page's accept left no event to handle"
    apply_op "$l" c '{"ops": [{"op": "handle", "seqs": ['"${ls[*]// /, }"']}]}' "live: handle op refused"
    lrun 4
    lrun 5
    apply_op "$l" r3 '{"ops": [{"op": "revise", "id": "Q3", "title": "Should the build cache its dependencies between runs?", "short": "Dependency cache", "force": true}]}' "live: title and short revise refused"
    grep -qE 'open: .*Q3 |Q3 .*to confirm' <<<"$(bash "$here/round.sh" --dir "$l" status)" && bad "live: status lists Q3 open or to confirm after the title and short revise"
    lrun 6
    leave_and_stop "$l"
    for n in 1 2 3 4 5 6; do grade "ui_live.$n" "$tmp/ul$n.out"; done
  }

  group_page() {
    pg="$tmp/page"
    mkdir -p "$pg/ops"
    cp tests/fixtures/journey/questions.json tests/fixtures/journey/responses.json "$pg/"
    bash "$here/round.sh" --dir "$pg" add-round --file tests/fixtures/ui_page/round.json --round 1 >/dev/null || bad "page: add-round refused"
    gport=$(serve "$pg")
    grun() { run_ui ui_page "$gport" "up$1" "$1"; }
    grevn=0
    grev() {
      grevn=$((grevn + 1))
      apply_op "$pg" "rev$grevn" '{"ops": [{"op": "revise", "id": "'"$1"'", '"$2"', "affects": "none", "keepAlternatives": true, "force": true}]}' "page: revise $1 refused"
    }
    grun 1
    grev Q1 '"rec": "Ship it on Tuesday. Watch the error logs for a week after."'
    grun 2
    grev Q1 '"rec": "Ship it on Wednesday."'
    grun 3
    grun 4
    grev Q3 '"rec": "The default image, pinned by digest.", "why": "A digest cannot move under a tag."'
    grun 5
    grun 6
    read -r -a gs <<<"$(unhandled "$pg")"
    apply_op "$pg" reply-q8 '{"ops": [{"op": "reply", "id": "Q8", "text": "The support team reads them first.", "seq": '"${gs[${#gs[@]} - 1]}"'}]}' "page: reply refused"
    grun 7
    grun 8
    grun 9
    apply_op "$pg" t '{"ops": [{"op": "add", "question": {"id": "Q9", "group": "g1", "stage": "interview", "short": "Notes owner", "title": "Who writes the release notes?", "recommendation": "The release owner.", "dependsOn": ["Q8"], "commits": [], "alternatives": [{"key": "a", "text": "Each author"}, {"key": "b", "text": "Nobody"}]}},
    {"op": "record-terminal", "id": "Q9", "decision": "accept"}]}' "page: add and record-terminal refused"
    "$py" -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); [q["terminal"].pop("rev", None) for q in d["questions"] if q["id"] == "Q9"]; json.dump(d, open(p, "w"))' "$pg/questions.json"
    grev Q9 '"rec": "The release owner, with the support lead."'
    apply_op "$pg" note-plain '{"ops": [{"op": "note-reply", "text": "Plain note: the owner is settled."}]}' "page: note-reply refused"
    apply_op "$pg" note-ask '{"ops": [{"op": "note-reply", "text": "Asking note: should support sign off?", "needsAnswer": true}]}' "page: note-reply --needs-answer refused"
    grun 10
    grun 11
    apply_op "$pg" k '{"ops": [{"op": "constraint", "text": "Builds stop at ten minutes."}, {"op": "constraint", "text": "Stdlib only."}]}' "page: constraint ops refused"
    apply_op "$pg" k1 '{"ops": [{"op": "revise", "id": "Q1", "checkedAgainst": ["C1"], "force": true}]}' "page: checkedAgainst revise refused"
    grun 12
    apply_op "$pg" k2 '{"ops": [{"op": "revise", "id": "Q1", "checkedAgainst": ["C1", "C2"], "force": true}]}' "page: checkedAgainst revise refused"
    apply_op "$pg" lock '{"ops": [{"op": "add", "question": {"id": "Q11", "group": "g1", "stage": "interview", "round": 2, "short": "Rollout", "title": "How wide is the first rollout?", "recommendation": "One region.", "dependsOn": [], "commits": [], "alternatives": [{"key": "a", "text": "Every region"}, {"key": "b", "text": "Staff only"}]}},
    {"op": "add", "question": {"id": "Q12", "group": "g1", "stage": "interview", "round": 3, "short": "Rollout gate", "title": "What gates the second region?", "recommendation": "A clean week of error logs.", "dependsOn": ["Q11"], "commits": [], "alternatives": [{"key": "a", "text": "A fixed date"}, {"key": "b", "text": "Nothing"}]}}]}' "page: the frontier-lock questions were refused"
    grun 13
    printf '%s' '{"frontierLock": "hard"}' >"$pg/settings.json"
    grun 14
    printf '%s' '{"frontierLock": "confirm"}' >"$pg/settings.json"
    apply_op "$pg" up '{"ops": [{"op": "add", "question": {"id": "Q13", "group": "g1", "stage": "interview", "round": 3, "short": "Rollback owner", "title": "Who can roll the first region back?", "recommendation": "The on-call engineer.", "dependsOn": ["Q11"], "commits": [], "alternatives": [{"key": "a", "text": "The release owner"}, {"key": "b", "text": "Anyone on the team"}]}}]}' "page: the upstream-changed question was refused"
    grun 15
    apply_op "$pg" reconfirm '{"ops": [{"op": "reconfirm", "ids": ["Q13"], "why": "The rollback owner does not turn on the rollout width."}]}' "page: reconfirm refused"
    grun 16
    apply_op "$pg" propose '{"ops": [{"op": "propose", "id": "Q14", "group": "g1", "short": "Health-check pause", "title": "Should the rollout pause on a failed health check?"},
    {"op": "propose", "id": "Q15", "group": "g1", "short": "Pause scope", "title": "Should a pause stop one region?"},
    {"op": "propose", "id": "Q16", "group": "g1", "short": "Pager", "title": "Should a pause page the on-call engineer?"}]}' "page: the propose ops were refused"
    grun 17
    grun 18
    apply_op "$pg" chain '{"ops": [{"op": "add", "question": {"id": "Q17", "group": "g1", "stage": "interview", "round": 1, "short": "Canary size", "title": "How big is the canary?", "recommendation": "One percent of traffic.", "dependsOn": [], "commits": [], "alternatives": [{"key": "a", "text": "Ten percent"}, {"key": "b", "text": "No canary"}]}},
    {"op": "add", "question": {"id": "Q18", "group": "g1", "stage": "interview", "round": 2, "short": "Canary share", "title": "What share of traffic does the canary take?", "recommendation": "One percent.", "dependsOn": [], "supersedes": "Q17", "commits": [], "alternatives": [{"key": "a", "text": "Ten percent"}, {"key": "b", "text": "Half"}]}},
    {"op": "add", "question": {"id": "Q19", "group": "g1", "stage": "interview", "round": 3, "short": "Canary traffic", "title": "How much traffic goes to the canary first?", "recommendation": "One percent for an hour.", "dependsOn": [], "supersedes": "Q18", "commits": [], "alternatives": [{"key": "a", "text": "Ten percent for a day"}, {"key": "b", "text": "Everything at once"}]}}]}' "page: the supersede chain was refused"
    grun 19
    apply_op "$pg" sweep '{"ops": [{"op": "record-terminal", "id": "Q1", "decision": "own", "text": "Ship on Wednesday after the code freeze."},
    {"op": "add-round", "round": 4, "meta": {"kind": "sweep"}, "restate": {"text": "Q1 is settled. Q20 reconciles it with the rollout window.", "decided": ["Q1"], "open": ["Q20"]},
    "questions": [{"id": "Q20", "group": "g1", "stage": "interview", "short": "Freeze conflict", "title": "Q1 ships inside the rollout window: which answer holds?", "recommendation": "Keep the Wednesday ship.", "basis": "Judgment", "dependsOn": [], "reconciles": ["Q1"], "commits": [], "alternatives": [{"key": "a", "text": "Move the rollout window"}, {"key": "b", "text": "Ship on Thursday"}]}]}]}' "page: the sweep round was refused"
    grun 20
    grun 21
    apply_op "$pg" hold '{"ops": [{"op": "wait", "id": "Q20", "waitsOn": "the freeze calendar"}]}' "page: the wait op was refused"
    grun 22
    apply_op "$pg" unhold '{"ops": [{"op": "wait", "id": "Q20", "clear": true}]}' "page: the wait clear was refused"
    bash "$here/round.sh" --dir "$pg" ensure-running --pacing single >/dev/null || bad "page: ensure-running --pacing refused"
    grun 23
    apply_op "$pg" later '{"ops": [{"op": "add", "question": {"id": "Q21", "group": "g1", "stage": "interview", "round": 4, "short": "Freeze notice", "title": "Who tells the team about the freeze?", "recommendation": "The release owner.", "basis": "Basis: verified, the release calendar\nInference: the owner already sends the calendar\nFlips if: the team moves release talk to a chat channel", "dependsOn": [], "commits": [], "alternatives": [{"key": "a", "text": "Each author"}, {"key": "b", "text": "Nobody"}]}}]}' "page: the later round-4 question was refused"
    apply_op "$pg" hold2 '{"ops": [{"op": "wait", "id": "Q12", "waitsOn": "the error-log baseline"}, {"op": "wait", "id": "Q20", "waitsOn": "the freeze calendar"}]}' "page: the second wait ops were refused"
    grun 24
    grun 25
    read -r -a gs <<<"$(unhandled "$pg")"
    apply_op "$pg" readback '{"ops": [{"op": "reply", "id": "Q21", "text": "Understood as: the release owner emails the team the day before the freeze.", "seq": '"${gs[${#gs[@]} - 1]}"'},
    {"op": "restate", "sections": {"goal": "Ship the release on Wednesday after the freeze."}}]}' "page: the read-back and restate were refused"
    grun 26
    apply_op "$pg" restate2 '{"ops": [{"op": "restate", "sections": {"goal": "Ship the release on Wednesday, with the release owner telling the team."}}]}' "page: the second restate was refused"
    grun 27
    leave_and_stop "$pg"
    for n in $(seq 1 27); do grade "ui_page.$n" "$tmp/up$n.out"; done
  }

  for grp in $groups; do "group_$grp"; done
else
  browser=0
  for grp in $groups; do browser=$((browser + CHECKS[$grp])); done
  echo "SKIP: $browser browser checks of groups ${groups# } not run (playwright-cli not found)" # discriminating-skip-ok: the API, watcher and hygiene checks above still grade this suite
  skip=$((skip + browser))
fi

echo "PASS=$pass FAIL=$fail SKIP=$skip"
[[ "$fail" -eq 0 ]]
