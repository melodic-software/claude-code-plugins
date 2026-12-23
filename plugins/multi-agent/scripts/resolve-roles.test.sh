#!/usr/bin/env bash
# SC2016 is disabled file-wide: the single-quoted backticks are literal Markdown fences written into fixtures.
# shellcheck disable=SC2016
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PROJECT_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/resolve-roles.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

fixture() {
  mkdir -p "$T/$1/repo/.claude" "$T/$1/repo/docs/conventions" "$T/$1/home/.claude"
  git -C "$T/$1/repo" init -q
}
run() {
  local c="$1"
  shift
  "$SUT" --root "$T/$c/repo" --home "$T/$c/home" "$@" 2>"$T/$c.err"
}

fixture plain
out="$(run plain all --session-model best)"
assert_contains "frontier session: worker fan-out names opus" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "frontier session: orchestrator fan-out names opus at medium" "$out" '"orchestrator":{"role":"orchestrator","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "frontier session: verifier fan-out names opus at medium" "$out" '"verifier":{"role":"verifier","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "frontier session: retrieval keeps sonnet medium in both variants" "$out" '"retrieval":{"role":"retrieval","single":{"model":"sonnet","omit_model":false,"effort":"medium","guarded":false},"fanout":{"model":"sonnet","omit_model":false,"effort":"medium","guarded":false}'
assert_contains "frontier session: the single judge may inherit" "$out" '"verifier":{"role":"verifier","single":{"model":"inherit","omit_model":true'
assert_contains "frontier session flagged" "$out" '"session_frontier":true'

out="$(run plain all --session-model fable)"
assert_contains "fable session stays frontier: worker fan-out names opus" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "fable session is flagged frontier" "$out" '"session_model":"fable","session_frontier":true'

out="$(run plain all --session-model opus)"
assert_contains "non-frontier session: worker fan-out omits model" "$out" '"fanout":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false}'
assert_lacks "non-frontier session: no variant is guarded" "$out" '"guarded":true'

out="$(run plain all)"
assert_contains "unknown session: worker fan-out names opus" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus"'
assert_contains "unknown session is treated as frontier" "$out" '"session_model":null,"session_frontier":true'

out="$(run plain worker --session-model sonnet --workload research)"
assert_contains "research workload keeps the worker's own effort" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"medium"'
assert_lacks "one role asked, one role returned" "$out" '"verifier"'

out="$(run plain worker --session-model opus --workload mechanical)"
assert_contains "mechanical workload: worker runs sonnet at medium in both variants" "$out" '"single":{"model":"sonnet","omit_model":false,"effort":"medium","guarded":false},"fanout":{"model":"sonnet","omit_model":false,"effort":"medium","guarded":false}'

out="$(run plain worker --session-model opus --workload code)"
assert_contains "code workload: worker keeps inherit" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"medium"'

fixture mechoptout
printf 'schema: 1\nroles:\n  worker:\n    workloads:\n      mechanical:\n        model: inherit\n' >"$T/mechoptout/repo/docs/conventions/multi-agent.yaml"
out="$(run mechoptout worker --session-model opus --workload mechanical)"
assert_contains "team layer restores inherit for mechanical work" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"inherit","omit_model":true'

fixture declared
printf 'schema: 1\nworkloads:\n  deep: true\nroles:\n  worker:\n    workloads:\n      deep:\n        model: opus\n        effort: high\n' >"$T/declared/repo/docs/conventions/multi-agent.yaml"
out="$(run declared worker --session-model sonnet --workload deep)"
assert_eq "declared workload resolves" 0 "$?"
assert_contains "declared workload: worker takes its model and effort" "$out" '"single":{"model":"opus","omit_model":false,"effort":"high","guarded":false}'
assert_contains "declared workload: values come from the team layer" "$out" '"source":{"model":"team","effort":"team"},"basis":{"model":"config","fanout_model":"config","effort":"config"}'
assert_contains "declared workload named in the output" "$out" '"workload":"deep"'
out="$(run declared worker --session-model opus --workload mechanical)"
assert_contains "declaring a workload keeps the bundled ones" "$out" '"single":{"model":"sonnet"'

fixture concern
printf 'schema: 1\nroles:\n  worker:\n    effort: high\n' >"$T/concern/repo/docs/conventions/multi-agent.yaml"
out="$(run concern worker --session-model opus)"
assert_contains "concern YAML: its value resolves from the team layer" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"high","guarded":false}'
assert_contains "concern YAML: the layer names the source of each value" "$out" '"source":{"model":"bundled","effort":"team"}'
assert_contains "concern YAML: the team row names the YAML path" "$out" '"layer":"team","path":"'"$T/concern/repo/docs/conventions/multi-agent.yaml"'","state":"read"'

printf 'schema: 1\nroles:\n  worker:\n    effort: max\n' >"$T/concern/repo/.claude/multi-agent.yaml"
out="$(run concern worker --session-model opus)"
assert_contains "retired file beside the YAML: the YAML value wins" "$out" '"effort":"high","guarded":false}'
rm "$T/concern/repo/docs/conventions/multi-agent.yaml"
out="$(run concern worker --session-model opus)"
assert_contains "YAML absent: the bundled value resolves" "$out" '"source":{"model":"bundled","effort":"bundled"}'
assert_contains "YAML absent: the team row names the YAML as absent" "$out" '"layer":"team","path":"'"$T/concern/repo/docs/conventions/multi-agent.yaml"'","state":"absent"'
assert_lacks "YAML absent: the retired file is not read" "$out" '"state":"read"'

fixture bound
mkdir -p "$T/bound/repo/team-docs"
printf '<!-- BEGIN GENERATED: convention-home -->\nConventions live in `team-docs`.\n<!-- END GENERATED: convention-home -->\n' >"$T/bound/repo/AGENTS.md"
printf 'schema: 1\nroles:\n  worker:\n    effort: xhigh\n' >"$T/bound/repo/team-docs/multi-agent.yaml"
out="$(run bound worker --session-model opus)"
assert_contains "bound home: the YAML under the home is the team layer" "$out" '"effort":"xhigh","guarded":false}'

fixture crosslayer
printf 'schema: 1\nworkloads:\n  deep: true\n' >"$T/crosslayer/user.yaml"
printf 'schema: 1\nroles:\n  verifier:\n    workloads:\n      deep:\n        effort: max\n' >"$T/crosslayer/repo/docs/conventions/multi-agent.local.yaml"
out="$(run crosslayer verifier --session-model opus --workload deep --user-file "$T/crosslayer/user.yaml")"
assert_contains "user-config declaration, personal override value" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"max"'
assert_lacks "declared across layers: no undeclared note" "$out" 'undeclared'

fixture undeclared
printf 'schema: 1\nroles:\n  worker:\n    workloads:\n      deep:\n        model: opus\n' >"$T/undeclared/repo/docs/conventions/multi-agent.yaml"
out="$(run undeclared worker --session-model opus)"
assert_contains "undeclared workload key reported" "$out" "team: roles.worker.workloads.deep.model ignored: undeclared workload 'deep'"
run undeclared worker --session-model opus --workload deep >/dev/null
assert_eq "undeclared workload exits 2" 2 "$?"
assert_contains "undeclared workload error lists the declared ones" "$(cat "$T/undeclared.err")" "unknown workload 'deep' (declared: code research mechanical)"

fixture badecl
printf 'schema: 1\nworkloads:\n  deep: yes\n  mechanical: false\n' >"$T/badecl/repo/docs/conventions/multi-agent.yaml"
out="$(run badecl worker --session-model opus)"
assert_contains "declaration value outside true/false rejected" "$out" "workloads.deep rejected: 'yes'"
assert_contains "withdrawn bundled workload: its bundled key is ignored" "$out" "bundled: roles.worker.workloads.mechanical.model ignored: undeclared workload 'mechanical'"
run badecl worker --session-model opus --workload mechanical >/dev/null
assert_eq "withdrawn workload exits 2" 2 "$?"

fixture badname
printf 'schema: 1\nworkloads:\n  "a b": true\n' >"$T/badname/repo/docs/conventions/multi-agent.yaml"
out="$(run badname worker --session-model opus)"
assert_eq "bad workload name still exits 0" 0 "$?"
assert_contains "bad workload name rejected" "$out" "workloads.a b ignored: a workload name holds only letters, digits, _ and -, and does not start with -"

out="$("$SCRIPT_DIR/../skills/route/scripts/route.sh" worker deep session=opus --root "$T/declared/repo" --home "$T/declared/home" 2>/dev/null)"
assert_contains "route.sh passes a declared workload" "$out" '"workload":"deep"'

fixture collide
printf 'schema: 1\nworkloads:\n  a-b: true\n  a_H_b: false\nroles:\n  worker:\n    workloads:\n      a-b:\n        model: opus\n' >"$T/collide/repo/docs/conventions/multi-agent.yaml"
out="$(run collide worker --session-model sonnet --workload a-b)"
assert_eq "a-b stays declared beside a withdrawn a_H_b" 0 "$?"
printf 'schema: 1\nworkloads:\n  a-b: true\n  a_H_b: true\nroles:\n  worker:\n    workloads:\n      a-b:\n        model: opus\n      a_H_b:\n        model: sonnet\n' >"$T/collide/repo/docs/conventions/multi-agent.yaml"
out="$(run collide worker --session-model opus --workload a-b)"
assert_contains "a-b keeps its own model beside a_H_b" "$out" '"single":{"model":"opus"'

fixture dashname
printf 'schema: 1\nworkloads:\n  "-deep": true\n' >"$T/dashname/repo/docs/conventions/multi-agent.yaml"
out="$(run dashname worker --session-model opus)"
assert_contains "leading-hyphen workload name rejected" "$out" "workloads.-deep ignored: a workload name holds only letters, digits, _ and -, and does not start with -"

run plain nosuch >/dev/null
assert_eq "unknown role exits 2" 2 "$?"
assert_contains "unknown role lists the valid roles" "$(cat "$T/plain.err")" "valid roles: orchestrator worker verifier retrieval"

run plain all --session-model gpt >/dev/null
assert_eq "unknown session model exits 2" 2 "$?"

out="$(run plain all --session-model best)"
assert_eq "best is accepted as a frontier session model" 0 "$?"
assert_contains "best session is treated as frontier" "$out" '"session_model":"best","session_frontier":true'

fixture bestrole
printf 'schema: 1\nroles:\n  worker:\n    model: best\n' >"$T/bestrole/repo/docs/conventions/multi-agent.yaml"
out="$(run bestrole worker --session-model opus)"
assert_contains "best role model: launch-only alias translated to opus for Agent dispatch" "$out" '"single":{"model":"opus","omit_model":false,"effort":"medium","guarded":false}'
assert_contains "best role model: fan-out is guarded to opus" "$out" '"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "best role model: translation is noted" "$out" "launch-only alias 'best' translated to 'opus' for Agent dispatch"
assert_lacks "best role model: never emits raw best to Agent dispatch" "$out" '"model":"best"'

fixture bestfanout
printf 'schema: 1\nfanout:\n  frontier_guard: false\nroles:\n  worker:\n    model: best\n' >"$T/bestfanout/repo/docs/conventions/multi-agent.yaml"
out="$(run bestfanout worker --session-model opus)"
assert_contains "best with guard off: both single and fanout translate to opus" "$out" '"single":{"model":"opus","omit_model":false,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":false}'
assert_lacks "best with guard off: never emits raw best" "$out" '"model":"best"'

fixture newlayers
printf 'schema: 1\nroles:\n  worker:\n    effort: high\n' >"$T/newlayers/user.yaml"
printf 'schema: 1\nroles:\n  worker:\n    model: sonnet\n' >"$T/newlayers/repo/docs/conventions/multi-agent.local.yaml"
out="$(run newlayers worker --session-model opus --user-file "$T/newlayers/user.yaml")"
assert_contains "new layers: user file effort and personal override model merge per key" "$out" '"single":{"model":"sonnet","omit_model":false,"effort":"high"'
assert_contains "new layers: source names user-config and personal-override" "$out" '"source":{"model":"personal-override","effort":"user-config"}'
assert_contains "new layers: the personal row names the home path" "$out" '"layer":"personal-override","path":"'"$T/newlayers/repo/docs/conventions/multi-agent.local.yaml"'","state":"read"'
assert_lacks "new layers: no old-path warning" "$out" 'old path'

fixture tilde
printf 'schema: 1\nroles:\n  worker:\n    effort: high\n' >"$T/tilde/home/user.yaml"
out="$(run tilde worker --session-model opus --user-file \~/user.yaml)"
assert_contains "tilde: a leading ~/ reads the file under the home" "$out" '"layer":"user-config","path":"'"$T/tilde/home/user.yaml"'","state":"read"'
out="$(run tilde worker --session-model opus --user-file user.yaml)"
assert_eq "relative: the resolver still exits 0" 0 "$?"
assert_contains "relative: the note asks for an absolute path" "$out" "user-config layer skipped: the role_map_file option 'user.yaml' is not an absolute path; set an absolute path in /config"
assert_contains "relative: the user layer is absent" "$out" '"layer":"user-config","path":"","state":"absent"'
case "$OSTYPE" in
  msys* | cygwin*) drive_file="$(cygpath -m "$T/tilde/home/user.yaml")" ;;
  *)
    drive_file='C:/user.yaml'
    mkdir "$T/tilde/C:"
    cp "$T/tilde/home/user.yaml" "$T/tilde/C:/user.yaml"
    out="$(cd "$T/tilde" && run tilde worker --session-model opus --user-file "$drive_file")"
    assert_contains "drive path: relative outside Windows" "$out" "'C:/user.yaml' is not an absolute path"
    ;;
esac
out="$(cd "$T/tilde" && OSTYPE=msys run tilde worker --session-model opus --user-file "$drive_file")"
assert_contains "drive path: absolute on Windows" "$out" '"layer":"user-config","path":"'"$drive_file"'","state":"read"'

fixture oldonly
printf 'schema: 1\nroles:\n  worker:\n    effort: high\n' >"$T/oldonly/home/.claude/multi-agent.yaml"
printf 'schema: 1\nroles:\n  worker:\n    model: sonnet\n' >"$T/oldonly/repo/.claude/multi-agent.local.yaml"
out="$(run oldonly worker --session-model opus --user-file '${user_config.role_map_file}')"
assert_contains "old only: old files are not read and bundled defaults apply" "$out" '"single":{"model":"inherit","omit_model":true,"effort":"medium"'
assert_contains "old only: source stays bundled" "$out" '"source":{"model":"bundled","effort":"bundled"}'
assert_lacks "old only: no old-path warning emitted" "$out" 'old path'
assert_eq "old only: no stderr warning" "" "$(cat "$T/oldonly.err")"

fixture optout
printf 'schema: 1\nfanout:\n  frontier_guard: false\n' >"$T/optout/repo/docs/conventions/multi-agent.yaml"
out="$(run optout worker --session-model best)"
assert_contains "guard off: frontier fan-out inherits" "$out" '"fanout":{"model":"inherit","omit_model":true'

fixture explicit
printf 'schema: 1\nroles:\n  worker:\n    model: fable\n' >"$T/explicit/repo/docs/conventions/multi-agent.yaml"
out="$(run explicit worker --session-model opus)"
assert_contains "explicit fable worker: single keeps fable" "$out" '"single":{"model":"fable"'
assert_contains "explicit fable worker: fan-out names opus" "$out" '"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'

fixture malformed
printf 'schema: 1\nroles:\n\tworker:\n' >"$T/malformed/repo/docs/conventions/multi-agent.yaml"
printf 'schema: 1\nroles:\n  worker:\n    effort: low\n' >"$T/malformed/repo/docs/conventions/multi-agent.local.yaml"
out="$(run malformed worker --session-model opus)"
assert_eq "malformed layer still exits 0" 0 "$?"
assert_contains "malformed layer is named with its line" "$out" 'team layer skipped:'
assert_contains "malformed layer state is skipped" "$out" '"layer":"team"'
assert_contains "the personal override still applies" "$out" '"effort":"low"'

fixture schema
printf 'schema: 2\nroles:\n  worker:\n    effort: low\n' >"$T/schema/repo/docs/conventions/multi-agent.yaml"
out="$(run schema worker --session-model opus)"
assert_contains "schema 2 layer skipped" "$out" 'does not declare schema: 1'
assert_contains "bundled effort kept" "$out" '"effort":"medium"'

fixture reject
printf 'schema: 1\nroles:\n  worker:\n    model: claude-opus-5-5\n    effort: turbo\n  judge:\n    model: opus\n' >"$T/reject/repo/docs/conventions/multi-agent.yaml"
out="$(run reject all --session-model opus)"
assert_contains "full model id rejected" "$out" "roles.worker.model rejected: 'claude-opus-5-5'"
assert_contains "unknown effort rejected" "$out" "roles.worker.effort rejected: 'turbo'"
assert_contains "unknown role in a layer ignored" "$out" "unknown role 'judge'"

fixture level
printf 'schema: 1\nverification: standard\nverification_skills:\n  audit-defaults: strict\nmode: fast\nfrontier: bogus\n' >"$T/level/repo/docs/conventions/multi-agent.yaml"
out="$(run level all --session-model opus)"
assert_lacks "verification is not an unknown key" "$out" "verification ignored"
assert_lacks "verification_skills is not an unknown key" "$out" "verification_skills.audit-defaults ignored"
assert_contains "another key in the same layer is still unknown" "$out" "team: mode ignored: unknown key"
assert_contains "the team layer is still read" "$out" "frontier rejected: 'bogus'"
fixture ctrl
printf 'schema: 1\nroles:\n  worker:\n    effort: \033[31mred\n' >"$T/ctrl/repo/docs/conventions/multi-agent.yaml"
out="$(run ctrl all --session-model opus)"
assert_contains "control characters in a rejected value are replaced" "$out" "effort rejected: '?[31mred'"
if ! command -v node >/dev/null 2>&1; then
  pass "output with a control-character value is valid JSON (skipped: no node)"
elif printf '%s' "$out" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null; then
  pass "output with a control-character value is valid JSON"
else
  fail "output with a control-character value is valid JSON" "parses" "$out"
fi
assert_contains "rejected keys fall back to the layer below" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium"'

fixture frontiercomma
printf 'schema: 1\nfrontier: opus,\n' >"$T/frontiercomma/repo/docs/conventions/multi-agent.yaml"
out="$(run frontiercomma worker --session-model opus)"
assert_contains "trailing comma in frontier rejected" "$out" "frontier rejected: 'opus,'"
assert_contains "rejected frontier keeps the bundled list" "$out" '"session_frontier":false'

mkdir -p "$T/homeroot/docs/conventions"
git -C "$T/homeroot" init -q
printf 'schema: 1\nroles:\n  worker:\n    effort: low\n' >"$T/homeroot/docs/conventions/multi-agent.local.yaml"
out="$("$SUT" --root "$T/homeroot" --home "$T/homeroot" worker 2>/dev/null)"
assert_contains "home root: personal override not applicable" "$out" 'not-applicable (home root)'
assert_contains "home root: personal override value not applied" "$out" '"effort":"medium"'

fixture haikurole
printf 'schema: 1\nroles:\n  retrieval:\n    model: haiku\n' >"$T/haikurole/user.yaml"
out="$(run haikurole all --session-model opus --user-file "$T/haikurole/user.yaml")"
assert_lacks "user layer haiku retrieval: rejected fail-closed" "$out" '"model":"haiku"'
assert_contains "user layer haiku retrieval: falls back to bundled sonnet" "$out" '"retrieval":{"role":"retrieval","single":{"model":"sonnet"'
assert_contains "user layer haiku retrieval: rejection cites routing-rubric" "$out" 'roles.retrieval.model rejected: '\''haiku'\'' is forbidden by owner decision (reference/routing-rubric.md)'

run plain all --session-model haiku >/dev/null
assert_eq "haiku session model fails closed with exit 2" 2 "$?"
assert_contains "haiku session error cites routing-rubric" "$(cat "$T/plain.err")" 'reference/routing-rubric.md'

fixture haikufan
printf 'schema: 1\nfanout:\n  model: haiku\n' >"$T/haikufan/user.yaml"
out="$(run haikufan all --session-model best --user-file "$T/haikufan/user.yaml")"
assert_lacks "haiku fan-out model: rejected fail-closed" "$out" '"model":"haiku"'
assert_contains "haiku fan-out model: falls back to bundled opus" "$out" '"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "haiku fan-out model: rejection cites routing-rubric" "$out" 'fanout.model rejected: '\''haiku'\'' is forbidden'

fixture haikubundled
printf 'schema: 1\nfrontier: best\nfanout:\n  model: opus\nroles:\n  worker:\n    model: haiku\n    effort: medium\n' >"$T/haikubundled/defaults.yaml"
run haikubundled worker --session-model opus --defaults "$T/haikubundled/defaults.yaml" >/dev/null
assert_eq "bundled haiku default fails closed with exit 2" 2 "$?"

out="$("$SUT" spec)"
assert_eq "spec subcommand exits 0" 0 "$?"
assert_contains "spec exports frontier tier best" "$out" '"tiers":{"frontier":"best","strong":"opus","fast":"sonnet"}'
assert_contains "spec exports both best and fable in frontier guard set" "$out" '"frontier":["best","fable"]'
assert_contains "spec exports dispatch_aliases without best" "$out" '"dispatch_aliases":["opus","sonnet","fable"]'
assert_contains "spec exports launch_alias_dispatch_map" "$out" '"launch_alias_dispatch_map":{"best":"opus"}'
assert_contains "spec exports forbidden haiku" "$out" '"forbidden_aliases":["haiku"]'
assert_contains "spec exports verifier floor rule" "$out" '"verifier_floor":"verifier >= worker"'
assert_contains "spec exports effort escalation rule" "$out" '"effort_escalation":{"worker_start":"medium","on_failure":"high"}'
assert_contains "spec exports orchestrator default medium effort" "$out" '"orchestrator":{"model":"inherit","effort":"medium"}'
assert_contains "spec exports verifier default medium effort" "$out" '"verifier":{"model":"inherit","effort":"medium"}'
if ! command -v node >/dev/null 2>&1; then
  pass "spec output is valid JSON (skipped: no node)"
elif printf '%s' "$out" | node -e 'const s = JSON.parse(require("fs").readFileSync(0,"utf8")); if (s.allowed_aliases.includes("haiku") || !s.allowed_aliases.includes("best") || s.dispatch_aliases.includes("best") || s.launch_alias_dispatch_map.best !== "opus") process.exit(1);' 2>/dev/null; then
  pass "spec output is valid JSON with best launch-mapped to opus and haiku excluded"
else
  fail "spec output is valid JSON with best launch-mapped to opus and haiku excluded" "parses" "$out"
fi

out="$("$SUT" pointers)"
assert_contains "pointers lists each role's as_of" "$out" $'worker\tas_of\t2026-11-16'
assert_contains "pointers lists the fan-out guard basis" "$out" $'fanout\tpointer\thttps://code.claude.com/docs/en/workflows#cost'
assert_contains "pointers lists a role's per-value basis" "$out" $'verifier\tbasis_effort\tjudgment'

pointers="$out"
for r in orchestrator worker verifier retrieval; do
  workload_fields="$(awk -f "$SCRIPT_DIR/yaml-subset.awk" "$SCRIPT_DIR/../reference/defaults.yaml" |
    awk -F '\t' -v r="$r" 'split($1, k, ".") == 5 && k[1] == "roles" && k[2] == r && k[3] == "workloads" { print k[4] "_" k[5] }')"
  # shellcheck disable=SC2086
  for f in model effort $workload_fields; do
    basis="$(awk -F '\t' -v r="$r" -v k="basis_$f" '$1 == r && $2 == k { print $3 }' <<<"$pointers")"
    case "$basis" in
      upstream)
        ptr="$(awk -F '\t' -v r="$r" -v k="pointer_$f" '$1 == r && $2 == k { print $3 }' <<<"$pointers")"
        claim="$(awk -F '\t' -v r="$r" -v k="claim_$f" '$1 == r && $2 == k { print $3 }' <<<"$pointers")"
        if [[ "$ptr" == https://*#* && -n "$claim" ]]; then
          pass "$r.$f: upstream basis names an anchored pointer and a claim"
        else
          fail "$r.$f: upstream basis names an anchored pointer and a claim" "pointer_$f URL#anchor and claim_$f" "pointer='$ptr' claim='$claim'"
        fi
        ;;
      judgment)
        reason="$(awk -F '\t' -v r="$r" -v k="reason_$f" '$1 == r && $2 == k { print $3 }' <<<"$pointers")"
        if [[ -n "$reason" ]]; then pass "$r.$f: judgment basis gives a reason"; else fail "$r.$f: judgment basis gives a reason" "reason_$f" "(none)"; fi
        ;;
      *) fail "$r.$f: basis recorded" "upstream or judgment" "'$basis'" ;;
    esac
  done
done

out="$(run plain all --session-model fable)"
assert_contains "fable session stays frontier: worker fan-out names opus" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"opus","omit_model":false,"effort":"medium","guarded":true}'
assert_contains "fable session is flagged frontier" "$out" '"session_model":"fable","session_frontier":true'

out="$(run plain all --session-model opus)"
assert_contains "worker basis: judgment model, upstream effort" "$out" '"worker":{"role":"worker","single":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"fanout":{"model":"inherit","omit_model":true,"effort":"medium","guarded":false},"source":{"model":"bundled","effort":"bundled"},"basis":{"model":"judgment","fanout_model":"judgment","effort":"upstream"}}'

out="$(run plain worker --session-model best)"
assert_contains "guarded fan-out: the guard's model is not labeled with the role's basis" "$out" '"basis":{"model":"judgment","fanout_model":"unrecorded","effort":"upstream"}'
fixture guardconfig
printf 'schema: 1\nroles:\n  worker:\n    model: best\n' >"$T/guardconfig/repo/docs/conventions/multi-agent.yaml"
out="$(run guardconfig worker --session-model opus)"
assert_contains "guarded consumer model: single config, fan-out the bundled guard" "$out" '"basis":{"model":"config","fanout_model":"unrecorded","effort":"upstream"}'

out="$(run plain worker --session-model opus --workload mechanical)"
assert_contains "mechanical workload: sonnet model has its own judgment basis" "$out" '"source":{"model":"bundled","effort":"bundled"},"basis":{"model":"judgment","fanout_model":"judgment","effort":"upstream"}'
assert_contains "pointers lists the workload value's basis" "$pointers" $'worker\tbasis_mechanical_model\tjudgment'

fixture basisconfig
printf 'schema: 1\nroles:\n  worker:\n    effort: high\n    basis_effort: upstream\n    basis_model: upstream\n' >"$T/basisconfig/repo/docs/conventions/multi-agent.yaml"
out="$(run basisconfig worker --session-model opus)"
assert_contains "consumer effort: basis config" "$out" '"source":{"model":"bundled","effort":"team"},"basis":{"model":"judgment","fanout_model":"judgment","effort":"config"}'
assert_contains "consumer basis key ignored" "$out" 'roles.worker.basis_model ignored: provenance keys are read from the bundled layer only'

fixture nobasis
printf 'schema: 1\nfrontier: fable\nfanout:\n  model: opus\nroles:\n  worker:\n    model: inherit\n    effort: medium\n' >"$T/nobasis/defaults.yaml"
out="$(run nobasis worker --session-model opus --defaults "$T/nobasis/defaults.yaml")"
assert_contains "no bundled basis: unrecorded" "$out" '"basis":{"model":"unrecorded","fanout_model":"unrecorded","effort":"unrecorded"}'

out="$(run plain worker --session-model opus)"
assert_contains "bundled vendors defaults emitted" "$out" '"vendors":{"routing":true,"trials":false,"auto_delegation":false,"trials_prove":null,"trials_fail":null,'
assert_contains "bundled vendors source layers recorded" "$out" '"source":{"routing":"bundled","trials":"bundled","auto_delegation":"bundled","trials_prove":null,"trials_fail":null,'

fixture vendorsvalid
cat >"$T/vendorsvalid/user.yaml" <<'YAML'
schema: 1
vendors:
  routing: true
  trials: true
  auto_delegation: true
  trials_prove: 3
  trials_fail: 2
  claude:
    in_use: true
    rank: 1
  codex:
    in_use: true
    rank: 2
  antigravity:
    in_use: false
    rank: 3
  sources:
    terminal-bench:
      enabled: false
YAML
cat >"$T/vendorsvalid/repo/docs/conventions/multi-agent.yaml" <<'YAML'
schema: 1
vendors:
  codex:
    rank: 1
  claude:
    rank: 2
YAML
out="$(run vendorsvalid worker --session-model opus --user-file "$T/vendorsvalid/user.yaml")"
assert_eq "valid vendors block exits 0" 0 "$?"
assert_lacks "valid vendors block produces no unknown key note" "$out" 'unknown key'
assert_contains "valid vendors block has no notes" "$out" '"notes":[]'
assert_contains "valid vendors block resolves layered values" "$out" '"vendors":{"routing":true,"trials":true,"auto_delegation":true,"trials_prove":3,"trials_fail":2,"claude":{"in_use":true,"rank":2},"codex":{"in_use":true,"rank":1},"antigravity":{"in_use":false,"rank":3},"sources":{"terminal-bench":{"enabled":false}},"source":{"routing":"user-config","trials":"user-config","auto_delegation":"user-config","trials_prove":"user-config","trials_fail":"user-config","claude":{"in_use":"user-config","rank":"team"},"codex":{"in_use":"user-config","rank":"team"},"antigravity":{"in_use":"user-config","rank":"user-config"},"sources":{"terminal-bench":{"enabled":"user-config"}}}}'
if ! command -v node >/dev/null 2>&1; then
  pass "valid vendors output is valid JSON (skipped: no node)"
elif printf '%s' "$out" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' 2>/dev/null; then
  pass "valid vendors output is valid JSON"
else
  fail "valid vendors output is valid JSON" "parses" "$out"
fi

fixture vendorsteamauto
cat >"$T/vendorsteamauto/repo/docs/conventions/multi-agent.yaml" <<'YAML'
schema: 1
vendors:
  auto_delegation: true
YAML
cat >"$T/vendorsteamauto/repo/docs/conventions/multi-agent.local.yaml" <<'YAML'
schema: 1
vendors:
  auto_delegation: true
YAML
out="$(run vendorsteamauto worker --session-model opus)"
assert_contains "repository layers cannot turn on auto-delegation" "$out" '"auto_delegation":false,'
assert_contains "repository auto-delegation keeps the bundled source" "$out" '"auto_delegation":"bundled"'
assert_contains "team auto-delegation is noted" "$out" 'team: vendors.auto_delegation ignored: only the user layer'
assert_contains "personal-override auto-delegation is noted" "$out" 'personal-override: vendors.auto_delegation ignored: only the user layer'

fixture vendorsinvalid
cat >"$T/vendorsinvalid/user.yaml" <<'YAML'
schema: 1
vendors:
  trials_fail: 2
YAML
cat >"$T/vendorsinvalid/repo/docs/conventions/multi-agent.yaml" <<'YAML'
schema: 1
vendors:
  trials_fail: 1
  trials_prove: 0
  claude:
    in_use: yes
    rank: high
  bogus: true
YAML
out="$(run vendorsinvalid worker --session-model opus --user-file "$T/vendorsinvalid/user.yaml")"
assert_eq "invalid vendors keys still exit 0" 0 "$?"
assert_contains "trials_fail: 1 is rejected" "$out" "team: vendors.trials_fail rejected: '1'"
assert_contains "trials_fail falls back to lower layer" "$out" '"trials_fail":2'
assert_contains "trials_prove: 0 is rejected" "$out" "team: vendors.trials_prove rejected: '0'"
assert_contains "invalid in_use is rejected" "$out" "team: vendors.claude.in_use rejected: 'yes'"
assert_contains "invalid rank is rejected" "$out" "team: vendors.claude.rank rejected: 'high'"
assert_contains "unknown vendors key is ignored" "$out" "team: vendors.bogus ignored: unknown key"

fixture vendorstiebreak
cat >"$T/vendorstiebreak/repo/docs/conventions/multi-agent.yaml" <<'YAML'
schema: 1
vendors:
  tiebreak: [vendor-order]
YAML
out="$(run vendorstiebreak worker --session-model opus)"
assert_contains "vendors.tiebreak is ignored as unknown key" "$out" "team: vendors.tiebreak.0 ignored: unknown key"
assert_lacks "vendors.tiebreak is not emitted in output" "$out" '"tiebreak"'

printf '\n%d cases, %d failed\n' "$CASES" "$FAILED"
((FAILED == 0))
