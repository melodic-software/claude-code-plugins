#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARSER="$SCRIPT_DIR/yaml-subset.awk"
DEFAULTS="$SCRIPT_DIR/../reference/defaults.yaml"

usage() {
  cat <<'EOF'
resolve-roles.sh: resolve the multi-agent role map through the config cascade.

LAYERS, bottom to top, each overriding per key:
  bundled      reference/defaults.yaml
  user-config  the file the role_map_file userConfig option names (--user-file)
  team         <root>/<home>/multi-agent.yaml (<home> is the convention home
               the repository binds, else docs/conventions)
  personal-override <root>/<home>/multi-agent.local.yaml
Old ~/.claude/multi-agent.yaml and <root>/.claude/multi-agent.local.yaml files
are not read.
Team and personal-override apply only when lib/config-root.sh classifies <root> as
`repo`; a team or personal-override path that is the user layer's file is read once.
A layer that does not parse, or declares a schema other than 1, is skipped
and named in `notes`. A key with a value outside its allowed set is rejected
and named; the layer below keeps the key. Keys and values: reference/config.md.

Every role resolves to two variants:
  single  a stage that runs one agent: the role's own model and effort.
  fanout  a stage that runs more than one agent. With fanout.frontier_guard
          on, a model that is `inherit` under a frontier or unknown session,
          or a frontier alias, becomes fanout.model.

Usage:
  resolve-roles.sh [options] <role|all>    JSON on stdout
  resolve-roles.sh pointers [--defaults F] TSV owner, key, value of every
                                           pointer*, as_of and recheck default
  resolve-roles.sh spec [--defaults F]     JSON machine-readable routing contract
Options:
  --workload <w>                        apply roles.<r>.workloads.<w> keys; <w>
                                        is a workload some layer declares
                                        (workloads.<w>: true); the bundled
                                        layer declares code, research and
                                        mechanical
  --session-model <alias>               the session model's alias (best, opus,
                                        sonnet, fable); omitted means unknown,
                                        which the guard treats as frontier;
                                        haiku is forbidden and exits 2
  --root <dir>      repository root (default: CLAUDE_PROJECT_DIR, else the
                    git toplevel)
  --home <dir>      the user's home for ~/ expansion and home-root detection
                    (default $HOME)
  --user-file <f>   the file the role_map_file option names; empty or an
                    unsubstituted ${user_config.role_map_file} means unset
  --defaults <f>    bundled layer (tests)

JSON shape: {"session_model", "session_frontier", "workload", "roles": {<role>:
{"role", "single": V, "fanout": V, "source": {"model", "effort"}, "basis":
{"model", "fanout_model", "effort"}}}, "vendors": {"routing", "trials",
"auto_delegation", "trials_prove", "trials_fail", "claude", "codex",
"antigravity", "sources", "source"}, "layers": [{"layer", "path", "state"}],
"notes": [...]}, where V is {"model", "omit_model", "effort", "guarded"}. A
basis is `upstream` or `judgment` as the bundled layer records it
(basis_<field> in reference/defaults.yaml), `config` when a consumer layer
supplied the value, or `unrecorded` when the bundled entry names none.
`fanout_model` is the fanout variant's model basis: the role's own unless the
guard replaced it, then fanout.model's. `omit_model` is true when model is `inherit`: the caller passes no model option
and the agent runs on the session model. `guarded` is true when the fan-out
guard replaced the model. Because `best` is a launch-only alias and not an
Agent-tool per-invocation `model` value, any variant that would emit `best` is
translated to `opus` after the fan-out guard runs, with a `notes` entry.
`haiku` fails closed: a consumer layer naming `haiku` is rejected with a
`notes` entry pointing at reference/routing-rubric.md (the layer below supplies
the key), and `--session-model haiku` or a bundled `haiku` default exits 2.

Exit: 0 resolved; 2 usage error, unknown role (valid roles on stderr),
undeclared workload (declared ones on stderr), forbidden haiku session/default,
or an unreadable bundled layer.
EOF
}

ALIASES=" best opus sonnet fable "
DISPATCH_ALIASES=" opus sonnet fable "
FORBIDDEN_ALIASES=" haiku "
EFFORTS=" low medium high xhigh max "
SOURCE_ID_RE='^[a-z0-9][a-z0-9-]*$'

die() {
  printf 'resolve-roles: %s\n' "$1" >&2
  exit 2
}

json_str() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//[$'\x01'-$'\x1f'$'\x7f']/?}"
  printf '"%s"' "$s"
}

parse() {
  awk -f "$PARSER" "$1"
}

MODE=resolve
TARGET=""
WORKLOAD=""
SESSION_MODEL=""
ROOT=""
USER_HOME_DIR="${HOME:-}"
USER_FILE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    pointers) MODE=pointers ;;
    spec) MODE=spec ;;
    --workload | --session-model | --root | --home | --user-file | --defaults)
      [[ $# -gt 1 ]] || die "$1 needs a value"
      case "$1" in
        --workload) WORKLOAD="$2" ;;
        --session-model) SESSION_MODEL="$2" ;;
        --root) ROOT="$2" ;;
        --home) USER_HOME_DIR="$2" ;;
        --user-file) USER_FILE="$2" ;;
        *) DEFAULTS="$2" ;;
      esac
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*) die "unknown option '$1'" ;;
    *)
      [[ -z "$TARGET" ]] || die "one role or 'all', not '$TARGET' and '$1'"
      TARGET="$1"
      ;;
  esac
  shift
done

[[ -r "$DEFAULTS" ]] || die "bundled defaults unreadable: $DEFAULTS"
bundled="$(parse "$DEFAULTS")" || die "bundled defaults do not parse: $DEFAULTS: $bundled"

if [[ "$MODE" == pointers ]]; then
  awk -F '\t' '
    $1 ~ /^roles\.[^.]+\.(pointer[^.]*|basis_[^.]*|claim_[^.]*|reason_[^.]*|as_of|recheck)$/ { split($1, k, "."); print k[2] "\t" k[3] "\t" $2 }
    $1 ~ /^fanout\.(pointer[^.]*|basis_[^.]*|claim_[^.]*|reason_[^.]*|as_of|recheck)$/ { split($1, k, "."); print "fanout\t" k[2] "\t" $2 }' <<<"$bundled"
  exit 0
fi

kv_name() {
  local n="${1//_/_U_}"
  n="${n//-/_H_}"
  printf '%s' "${n//./_D_}"
}
set_kv() {
  local n
  n="$(kv_name "$1")"
  printf -v "VAL_$n" '%s' "$2"
  printf -v "SRC_$n" '%s' "$3"
}
kv_get() {
  local n
  n="$1_$(kv_name "$2")"
  printf '%s' "${!n:-}"
}
val() { kv_get VAL "$1"; }
src() { kv_get SRC "$1"; }

join() {
  local IFS=,
  printf '%s' "$*"
}

json_array_words() {
  local item parts=()
  for item in $1; do
    parts+=("$(json_str "$item")")
  done
  printf '[%s]' "$(join "${parts[@]+"${parts[@]}"}")"
}

ROLES=()
NOTES=()
LAYERS_JSON=()
WL_NAMES=()
WL_KEYS=()
WL_NAME_RE='^[A-Za-z0-9_][A-Za-z0-9_-]*$'
V_SOURCE_IDS=()

while IFS=$'\t' read -r key value; do
  [[ -n "$key" ]] || continue
  set_kv "$key" "$value" bundled
  if [[ "$key" =~ ^roles\.([^.]+)\.model$ ]]; then ROLES+=("${BASH_REMATCH[1]}"); fi
  if [[ "$key" =~ ^workloads\.([^.]+)$ ]]; then WL_NAMES+=("${BASH_REMATCH[1]}"); fi
  if [[ "$key" =~ ^roles\.[^.]+\.workloads\.([^.]+)\.(model|effort)$ ]]; then
    WL_KEYS+=("bundled"$'\t'"$key"$'\t'"${BASH_REMATCH[1]}")
  fi
  if [[ "$key" =~ ^vendors\.sources\.([^.]+)\.enabled$ ]]; then
    sid="${BASH_REMATCH[1]}"
    if [[ " ${V_SOURCE_IDS[*]+"${V_SOURCE_IDS[*]}"} " != *" $sid "* ]]; then
      V_SOURCE_IDS+=("$sid")
    fi
  fi
done <<<"$bundled"

if [[ "$MODE" == spec ]]; then
  frontier_val="$(val frontier)"
  frontier_parts=()
  IFS=',' read -ra _fp <<<"$frontier_val"
  for _fa in "${_fp[@]+"${_fp[@]}"}"; do
    [[ -n "$_fa" ]] || continue
    [[ "$FORBIDDEN_ALIASES" != *" $_fa "* ]] || die "bundled frontier contains forbidden alias '$_fa' (reference/routing-rubric.md)"
    frontier_parts+=("$(json_str "$_fa")")
  done
  frontier_primary="${_fp[0]:-best}"
  fanout_guard="$(val fanout.frontier_guard)"
  [[ -n "$fanout_guard" ]] || fanout_guard=true
  fanout_model="$(val fanout.model)"
  [[ -n "$fanout_model" ]] || fanout_model=opus
  [[ "$FORBIDDEN_ALIASES" != *" $fanout_model "* ]] || die "bundled fanout.model '$fanout_model' is forbidden (reference/routing-rubric.md)"
  spec_roles=()
  for r in "${ROLES[@]}"; do
    rm="$(val "roles.$r.model")"
    re="$(val "roles.$r.effort")"
    [[ "$FORBIDDEN_ALIASES" != *" $rm "* ]] || die "bundled roles.$r.model '$rm' is forbidden (reference/routing-rubric.md)"
    rw_parts=()
    for w in "${WL_NAMES[@]+"${WL_NAMES[@]}"}"; do
      [[ "$(val "workloads.$w")" == true ]] || continue
      wm="$(val "roles.$r.workloads.$w.model")"
      we="$(val "roles.$r.workloads.$w.effort")"
      [[ -z "$wm" && -z "$we" ]] && continue
      [[ -z "$wm" || "$FORBIDDEN_ALIASES" != *" $wm "* ]] || die "bundled roles.$r.workloads.$w.model '$wm' is forbidden (reference/routing-rubric.md)"
      wf=()
      [[ -n "$wm" ]] && wf+=("\"model\":$(json_str "$wm")")
      [[ -n "$we" ]] && wf+=("\"effort\":$(json_str "$we")")
      rw_parts+=("$(json_str "$w"):{$(join "${wf[@]}")}")
    done
    if ((${#rw_parts[@]} > 0)); then
      spec_roles+=("$(json_str "$r"):{\"model\":$(json_str "$rm"),\"effort\":$(json_str "$re"),\"workloads\":{$(join "${rw_parts[@]}")}}")
    else
      spec_roles+=("$(json_str "$r"):{\"model\":$(json_str "$rm"),\"effort\":$(json_str "$re")}")
    fi
  done
  worker_start="$(val roles.worker.effort)"
  [[ -n "$worker_start" ]] || worker_start=medium
  case "$worker_start" in
    low) on_failure=medium ;;
    medium) on_failure=high ;;
    high) on_failure=xhigh ;;
    *) on_failure=max ;;
  esac
  fast_alias="$(val roles.worker.workloads.mechanical.model)"
  [[ -n "$fast_alias" ]] || fast_alias=sonnet
  printf '{"schema":1,"tiers":{"frontier":%s,"strong":%s,"fast":%s},"allowed_aliases":%s,"dispatch_aliases":%s,"launch_alias_dispatch_map":{"best":"opus"},"forbidden_aliases":%s,"effort_levels":%s,"frontier":[%s],"fanout":{"frontier_guard":%s,"model":%s},"rules":{"verifier_floor":"verifier >= worker","security_surface_tier":"frontier","effort_escalation":{"worker_start":%s,"on_failure":%s}},"roles":{%s}}\n' \
    "$(json_str "$frontier_primary")" "$(json_str "$fanout_model")" "$(json_str "$fast_alias")" \
    "$(json_array_words "$ALIASES")" "$(json_array_words "$DISPATCH_ALIASES")" "$(json_array_words "$FORBIDDEN_ALIASES")" "$(json_array_words "$EFFORTS")" \
    "$(join "${frontier_parts[@]+"${frontier_parts[@]}"}")" "$fanout_guard" "$(json_str "$fanout_model")" \
    "$(json_str "$worker_start")" "$(json_str "$on_failure")" "$(join "${spec_roles[@]+"${spec_roles[@]}"}")"
  exit 0
fi

[[ -n "$TARGET" ]] || die "name a role or 'all'"
if [[ -n "$SESSION_MODEL" && "$FORBIDDEN_ALIASES" == *" $SESSION_MODEL "* ]]; then
  die "session model '$SESSION_MODEL' is forbidden by owner decision (see reference/routing-rubric.md)"
fi
[[ -z "$SESSION_MODEL" || "$ALIASES" == *" $SESSION_MODEL "* ]] ||
  die "unknown session model '$SESSION_MODEL' (valid:$ALIASES; omit when unknown)"

if [[ "$TARGET" != all && " ${ROLES[*]} " != *" $TARGET "* ]]; then
  printf 'resolve-roles: unknown role %s; valid roles: %s, or all\n' "$TARGET" "${ROLES[*]}" >&2
  exit 2
fi

valid_value() {
  case "$1" in
    model) [[ "$2" == inherit || "$ALIASES" == *" $2 "* ]] ;;
    fanout_model) [[ "$ALIASES" == *" $2 "* ]] ;;
    effort) [[ "$EFFORTS" == *" $2 "* ]] ;;
    frontier_guard | declared | bool) [[ "$2" == true || "$2" == false ]] ;;
    trials_prove) [[ "$2" =~ ^[1-9][0-9]*$ ]] ;;
    trials_fail) [[ "$2" =~ ^[1-9][0-9]*$ ]] && ((10#$2 >= 2)) ;;
    vendor_rank) [[ "$2" =~ ^-?(0|[1-9][0-9]*)$ ]] ;;
    frontier)
      local a parts=()
      [[ "$2" != *, ]] || return 1
      IFS=',' read -ra parts <<<"$2"
      ((${#parts[@]})) || return 1
      for a in "${parts[@]}"; do [[ "$ALIASES" == *" $a "* ]] || return 1; done
      ;;
    *) return 1 ;;
  esac
}

layer_state() {
  LAYERS_JSON+=("{\"layer\":$(json_str "$1"),\"path\":$(json_str "$2"),\"state\":$(json_str "$3")}")
}

apply_layer() {
  local label="$1" path="$2" records="$3" key value field role w sid=""
  if [[ "$(awk -F '\t' '$1=="schema"{print $2}' <<<"$records")" != 1 ]]; then
    NOTES+=("$label layer skipped: $path does not declare schema: 1")
    layer_state "$label" "$path" skipped
    return
  fi
  layer_state "$label" "$path" read
  while IFS=$'\t' read -r key value; do
    [[ -n "$key" && "$key" != schema ]] || continue
    role=""
    sid=""
    case "$key" in
      frontier) field=frontier ;;
      verification | verification_skills.*) continue ;;
      fanout.frontier_guard) field=frontier_guard ;;
      fanout.model) field=fanout_model ;;
      vendors.auto_delegation)
        if [[ "$label" != user-config ]]; then
          NOTES+=("$label: vendors.auto_delegation ignored: only the user layer (role_map_file) sets it, never a file inside a repository")
          continue
        fi
        field=bool
        ;;
      vendors.routing | vendors.trials) field=bool ;;
      vendors.trials_prove) field=trials_prove ;;
      vendors.trials_fail) field=trials_fail ;;
      *)
        if [[ "$key" =~ ^workloads\.([^.]+)$ ]]; then
          w="${BASH_REMATCH[1]}" field=declared
          if [[ ! "$w" =~ $WL_NAME_RE ]]; then
            NOTES+=("$label: ${key//[^[:print:]]/?} ignored: a workload name holds only letters, digits, _ and -, and does not start with -")
            continue
          fi
        elif [[ "$key" =~ ^roles\.([^.]+)\.(model|effort)$ ]]; then
          role="${BASH_REMATCH[1]}" field="${BASH_REMATCH[2]}"
        elif [[ "$key" =~ ^roles\.([^.]+)\.workloads\.([^.]+)\.(model|effort)$ ]]; then
          role="${BASH_REMATCH[1]}" w="${BASH_REMATCH[2]}" field="${BASH_REMATCH[3]}"
          if [[ ! "$w" =~ $WL_NAME_RE ]]; then
            NOTES+=("$label: ${key//[^[:print:]]/?} ignored: a workload name holds only letters, digits, _ and -, and does not start with -")
            continue
          fi
        elif [[ "$key" =~ ^vendors\.(claude|codex|antigravity)\.(in_use|rank)$ ]]; then
          if [[ "${BASH_REMATCH[2]}" == in_use ]]; then
            field=bool
          else
            field=vendor_rank
          fi
        elif [[ "$key" =~ ^vendors\.sources\.([^.]+)\.enabled$ ]]; then
          sid="${BASH_REMATCH[1]}"
          if [[ ! "$sid" =~ $SOURCE_ID_RE ]]; then
            NOTES+=("$label: ${key//[^[:print:]]/?} ignored: a source id holds only lowercase letters, digits and -, and does not start with -")
            continue
          fi
          field=bool
        elif [[ "$key" =~ ^(roles\.[^.]+|fanout)\.(pointer[^.]*|basis_[^.]*|claim_[^.]*|reason_[^.]*|as_of|recheck)$ ]]; then
          NOTES+=("$label: $key ignored: provenance keys are read from the bundled layer only")
          continue
        else
          NOTES+=("$label: $key ignored: unknown key")
          continue
        fi
        ;;
    esac
    if [[ -n "$role" && " ${ROLES[*]} " != *" $role "* ]]; then
      NOTES+=("$label: $key ignored: unknown role '$role' (valid: ${ROLES[*]})")
      continue
    fi
    if ! valid_value "$field" "$value"; then
      value="${value//[^[:print:]]/?}"
      if [[ "$value" == haiku || ",$value," == *,haiku,* ]]; then
        NOTES+=("$label: $key rejected: '${value:0:40}' is forbidden by owner decision (reference/routing-rubric.md); the layer below supplies it")
      else
        NOTES+=("$label: $key rejected: '${value:0:40}' is not an allowed value; the layer below supplies it")
      fi
      continue
    fi
    set_kv "$key" "$value" "$label"
    if [[ "$field" == declared ]]; then
      WL_NAMES+=("$w")
    elif [[ "$key" == *.workloads.* ]]; then
      WL_KEYS+=("$label"$'\t'"$key"$'\t'"$w")
    elif [[ -n "$sid" ]]; then
      if [[ " ${V_SOURCE_IDS[*]+"${V_SOURCE_IDS[*]}"} " != *" $sid "* ]]; then
        V_SOURCE_IDS+=("$sid")
      fi
    fi
  done <<<"$records"
}

read_layer() {
  local label="$1" path="$2" records where msg
  if ! records="$(parse "$path")"; then
    where="$(awk -F '\t' '$1=="error"{print $2}' <<<"$records")"
    msg="$(awk -F '\t' '$1=="error"{print $3}' <<<"$records")"
    NOTES+=("$label layer skipped: $path:$where: $msg")
    layer_state "$label" "$path" skipped
    return
  fi
  apply_layer "$label" "$path" "$records"
}

# shellcheck source=../lib/config-root.sh
. "$SCRIPT_DIR/../lib/config-root.sh"
[[ -n "$ROOT" ]] || ROOT="$(config_root_resolve)"
ROOT_CLASS="$(HOME="$USER_HOME_DIR" config_root_classify "$ROOT")"

USER_LAYER=""

[[ "$USER_FILE" == "\${user_config."* ]] && USER_FILE=""
[[ -n "$USER_HOME_DIR" && "$USER_FILE" == \~/* ]] && USER_FILE="$USER_HOME_DIR/${USER_FILE#\~/}"
if [[ -n "$USER_FILE" && "$USER_FILE" != /* ]]; then
  NOTES+=("user-config layer skipped: the role_map_file option '${USER_FILE//[^[:print:]]/?}' is not an absolute path; set an absolute path in /config")
  USER_FILE=""
fi
if [[ -n "$USER_FILE" && -f "$USER_FILE" ]]; then
  read_layer user-config "$USER_FILE"
  USER_LAYER="$USER_FILE"
else
  layer_state user-config "$USER_FILE" absent
fi

CONVENTION_HOME="docs/conventions"
if [[ -f "$SCRIPT_DIR/../lib/resolve-convention-home.sh" ]]; then
  home_out="$(bash "$SCRIPT_DIR/../lib/resolve-convention-home.sh" --root "$ROOT" 2>/dev/null)" && CONVENTION_HOME="$home_out"
fi
TEAM_CONCERN="$ROOT/$CONVENTION_HOME/multi-agent.yaml"
PERSONAL_OVERRIDE="$ROOT/$CONVENTION_HOME/multi-agent.local.yaml"
if [[ "$ROOT_CLASS" != repo ]]; then
  layer_state team "$TEAM_CONCERN" "not-applicable ($ROOT_CLASS root)"
  layer_state personal-override "$PERSONAL_OVERRIDE" "not-applicable ($ROOT_CLASS root)"
else
  if [[ -f "$TEAM_CONCERN" ]] && ! config_root_paths_same "$TEAM_CONCERN" "$USER_LAYER"; then
    read_layer team "$TEAM_CONCERN"
  else
    layer_state team "$TEAM_CONCERN" absent
  fi
  if [[ -f "$PERSONAL_OVERRIDE" ]] && ! config_root_paths_same "$PERSONAL_OVERRIDE" "$USER_LAYER"; then
    read_layer personal-override "$PERSONAL_OVERRIDE"
  else
    layer_state personal-override "$PERSONAL_OVERRIDE" absent
  fi
fi

DECLARED=" "
for w in "${WL_NAMES[@]+"${WL_NAMES[@]}"}"; do
  [[ "$(val "workloads.$w")" == true && "$DECLARED" != *" $w "* ]] && DECLARED+="$w "
done
for e in "${WL_KEYS[@]+"${WL_KEYS[@]}"}"; do
  IFS=$'\t' read -r label key w <<<"$e"
  [[ "$DECLARED" == *" $w "* ]] ||
    NOTES+=("$label: $key ignored: undeclared workload '$w' (declare it with workloads.$w: true)")
done
[[ -z "$WORKLOAD" || "$DECLARED" == *" $WORKLOAD "* ]] ||
  die "unknown workload '$WORKLOAD' (declared:${DECLARED% })"

FRONTIER=",$(val frontier),"
is_frontier() { [[ "$FRONTIER" == *",$1,"* ]]; }
SESSION_FRONTIER=true
[[ -n "$SESSION_MODEL" ]] && ! is_frontier "$SESSION_MODEL" && SESSION_FRONTIER=false

variant() {
  local omit=false
  [[ "$1" == inherit ]] && omit=true
  printf '{"model":%s,"omit_model":%s,"effort":%s,"guarded":%s}' \
    "$(json_str "$1")" "$omit" "$(json_str "$2")" "$3"
}

basis_of() {
  local b
  if [[ -z "$3" ]]; then
    printf 'unrecorded'
    return
  fi
  if [[ "$3" != bundled ]]; then
    printf 'config'
    return
  fi
  b="$(val "$1.basis_${4:+$4_}$2")"
  case "$b" in
    upstream | judgment) printf '%s' "$b" ;;
    *) printf 'unrecorded' ;;
  esac
}

role_json() {
  local r="$1" p="roles.$1" model effort ms es mw="" ew="" mb fb fan guarded=false w guard v
  model="$(val "$p.model")" ms="$(src "$p.model")"
  effort="$(val "$p.effort")" es="$(src "$p.effort")"
  if [[ -n "$WORKLOAD" ]]; then
    w="$p.workloads.$WORKLOAD"
    v="$(val "$w.model")"
    [[ -z "$v" ]] || model="$v" ms="$(src "$w.model")" mw="$WORKLOAD"
    v="$(val "$w.effort")"
    [[ -z "$v" ]] || effort="$v" es="$(src "$w.effort")" ew="$WORKLOAD"
  fi
  fan="$model"
  mb="$(basis_of "$p" model "$ms" "$mw")" fb="$mb"
  guard="$(val fanout.frontier_guard)"
  if [[ "${guard:-true}" == true ]]; then
    if [[ "$model" == inherit && "$SESSION_FRONTIER" == true ]] || is_frontier "$model"; then
      fan="$(val fanout.model)" guarded=true
      fan="${fan:-opus}"
      fb="$(basis_of fanout model "$(src fanout.model)")"
    fi
  fi
  local translated=false
  if [[ "$model" == best ]]; then
    model=opus
    translated=true
  fi
  if [[ "$fan" == best ]]; then
    fan=opus
    translated=true
  fi
  if [[ "$translated" == true ]]; then
    NOTES+=("$r: launch-only alias 'best' translated to 'opus' for Agent dispatch (docs/contracts/loop-lane/capability-aliases-tiers.md)")
  fi
  printf -v ROLE_JSON '%s:{"role":%s,"single":%s,"fanout":%s,"source":{"model":%s,"effort":%s},"basis":{"model":%s,"fanout_model":%s,"effort":%s}}' \
    "$(json_str "$r")" "$(json_str "$r")" "$(variant "$model" "$effort" false)" \
    "$(variant "$fan" "$effort" "$guarded")" "$(json_str "$ms")" "$(json_str "$es")" \
    "$(json_str "$mb")" "$(json_str "$fb")" "$(json_str "$(basis_of "$p" effort "$es" "$ew")")"
  [[ "$model" == inherit ]] && model="$SESSION_MODEL"
  [[ "$fan" == inherit ]] && fan="$SESSION_MODEL"
  if [[ "$FORBIDDEN_ALIASES" == *" $model "* || "$FORBIDDEN_ALIASES" == *" $fan "* ]]; then
    die "$r: haiku is forbidden by owner decision (see reference/routing-rubric.md)"
  fi
}

json_or_null() {
  if [[ -n "$1" ]]; then json_str "$1"; else printf 'null'; fi
}

raw_or_null() {
  if [[ -n "$1" ]]; then printf '%s' "$1"; else printf 'null'; fi
}

vendors_json() {
  local r t ad tp tf vn v_parts=() vs_parts=() s_parts=() ss_parts=() sorted_sids sid
  r="$(val vendors.routing)"
  [[ -n "$r" ]] || r=true
  t="$(val vendors.trials)"
  [[ -n "$t" ]] || t=false
  ad="$(val vendors.auto_delegation)"
  [[ -n "$ad" ]] || ad=false
  tp="$(raw_or_null "$(val vendors.trials_prove)")"
  tf="$(raw_or_null "$(val vendors.trials_fail)")"

  for vn in claude codex antigravity; do
    v_parts+=("$(json_str "$vn"):{\"in_use\":$(raw_or_null "$(val "vendors.$vn.in_use")"),\"rank\":$(raw_or_null "$(val "vendors.$vn.rank")")}")
    vs_parts+=("$(json_str "$vn"):{\"in_use\":$(json_or_null "$(src "vendors.$vn.in_use")"),\"rank\":$(json_or_null "$(src "vendors.$vn.rank")")}")
  done

  if ((${#V_SOURCE_IDS[@]} > 0)); then
    sorted_sids="$(printf '%s\n' "${V_SOURCE_IDS[@]}" | LC_ALL=C sort)"
    while IFS= read -r sid; do
      [[ -n "$sid" ]] || continue
      s_parts+=("$(json_str "$sid"):{\"enabled\":$(raw_or_null "$(val "vendors.sources.$sid.enabled")")}")
      ss_parts+=("$(json_str "$sid"):{\"enabled\":$(json_or_null "$(src "vendors.sources.$sid.enabled")")}")
    done <<<"$sorted_sids"
  fi

  printf '{"routing":%s,"trials":%s,"auto_delegation":%s,"trials_prove":%s,"trials_fail":%s,%s,"sources":{%s},"source":{"routing":%s,"trials":%s,"auto_delegation":%s,"trials_prove":%s,"trials_fail":%s,%s,"sources":{%s}}}' \
    "$r" "$t" "$ad" "$tp" "$tf" \
    "$(join "${v_parts[@]}")" "$(join "${s_parts[@]+"${s_parts[@]}"}")" \
    "$(json_or_null "$(src vendors.routing)")" \
    "$(json_or_null "$(src vendors.trials)")" \
    "$(json_or_null "$(src vendors.auto_delegation)")" \
    "$(json_or_null "$(src vendors.trials_prove)")" \
    "$(json_or_null "$(src vendors.trials_fail)")" \
    "$(join "${vs_parts[@]}")" "$(join "${ss_parts[@]+"${ss_parts[@]}"}")"
}

out_roles=()
for r in "${ROLES[@]}"; do
  if [[ "$TARGET" == all || "$TARGET" == "$r" ]]; then
    role_json "$r"
    out_roles+=("$ROLE_JSON")
  fi
done
notes_json=()
for n in "${NOTES[@]+"${NOTES[@]}"}"; do
  notes_json+=("$(json_str "$n")")
  printf 'resolve-roles: %s\n' "$n" >&2
done

session='null'
[[ -n "$SESSION_MODEL" ]] && session="$(json_str "$SESSION_MODEL")"
workload='null'
[[ -n "$WORKLOAD" ]] && workload="$(json_str "$WORKLOAD")"
printf '{"session_model":%s,"session_frontier":%s,"workload":%s,"roles":{%s},"vendors":%s,"layers":[%s],"notes":[%s]}\n' \
  "$session" "$SESSION_FRONTIER" "$workload" "$(join "${out_roles[@]}")" "$(vendors_json)" "$(join "${LAYERS_JSON[@]+"${LAYERS_JSON[@]}"}")" \
  "$(join "${notes_json[@]+"${notes_json[@]}"}")"
