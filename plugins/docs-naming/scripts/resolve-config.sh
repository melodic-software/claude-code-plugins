#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE="$SCRIPT_DIR/../skills/setup/templates/docs-naming.json"
# shellcheck source=../lib/layer-yaml.sh
. "$SCRIPT_DIR/../lib/layer-yaml.sh"
# shellcheck source=../lib/root-scopes.sh
. "$SCRIPT_DIR/../lib/root-scopes.sh"

SCHEMA=1
NEAREST_WINS=" rule regex redirect_map "
TEAM_ONLY=" generated "
KEY_ORDER="roots rule regex exempt_basenames exempt_paths exempt_extensions tiers sweep_exclude sweep_exclude_sites generated redirect_map"

die() {
  printf 'resolve-config: %s\n' "$1" >&2
  exit "${2:-2}"
}

usage() {
  cat <<'EOF'
resolve-config.sh — resolve the docs-naming consumer configuration.

Layers, per the config-cascade convention, applied in this order over the
bundled defaults: userConfig (the plugin's `file_names` option, a JSON object of
`file_names` keys), team (<home>/docs-naming.yaml), and a gitignored personal
override (<home>/docs-naming.local.yaml). <home> is the repository's convention
home (docs/conventions unless AGENTS.md or CLAUDE.md binds another), and the
YAML's keys are the `file_names` keys, validated by
schemas/docs-naming.schema.json. When --root is the home directory (or an
ancestor of it) or is not inside a git working tree, there is no team layer or
personal override, and `paths` reports both as not-applicable.
An option value holding a whole old file ({"schema": 1, "file_names": {...}}) is
read as its `file_names` object.

Usage:
  resolve-config.sh resolve [--root <dir>] [--home <dir>] [--user-config <json>]
  resolve-config.sh layers  [--root <dir>] [--home <dir>] [--user-config <json>]
  resolve-config.sh paths   [--root <dir>] [--home <dir>] [--user-config <json>]
  resolve-config.sh --help

  resolve  print the merged document (schema + file_names) on stdout
  layers   print `key<TAB>layers` lines, one per key, naming every layer that
           contributed, plus `!inert:<key>` lines for ignored declarations
  paths    print `layer<TAB>path<TAB>state` lines. The userConfig row's path is
           `file_names` and its state present, absent or invalid; then team and
           personal-override, each present, absent or a not-applicable reason

  --root         the repository root to resolve the team layer and personal
                 override against. Default: `git rev-parse --show-toplevel` from
                 the current directory, never the directory this script lives
                 in, so a worktree or a fixture is addressed explicitly.
  --home         the home directory used to classify whether --root is a home
                 root. Default: $HOME.
  --user-config  the `file_names` option's value. Default:
                 $CLAUDE_PLUGIN_OPTION_FILE_NAMES. Empty, or a literal
                 ${user_config.file_names} placeholder, is unset. A value that is
                 not one JSON object is named on stderr and ignored.

Exit: 0 resolved, 2 usage error or an unreadable or unparsable file layer
      (the file is named on stderr).
EOF
}

ACTION=""
ROOT=""
USER_HOME_DIR="${HOME:-}"
USER_CONFIG="${CLAUDE_PLUGIN_OPTION_FILE_NAMES:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    resolve | layers | paths)
      [[ -z "$ACTION" ]] || die "one action per run, got '$ACTION' and '$1'"
      ACTION="$1"
      ;;
    --root)
      shift
      [[ $# -gt 0 ]] || die "--root needs a directory"
      ROOT="$1"
      ;;
    --home)
      shift
      [[ $# -gt 0 ]] || die "--home needs a directory"
      USER_HOME_DIR="$1"
      ;;
    --user-config)
      shift
      [[ $# -gt 0 ]] || die "--user-config needs a value"
      USER_CONFIG="$1"
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument '$1' (actions: resolve, layers, paths)"
      ;;
  esac
  shift
done

[[ -n "$ACTION" ]] || die "no action given (actions: resolve, layers, paths)"
command -v jq >/dev/null 2>&1 || die "jq is required and is not on PATH"
[[ -f "$TEMPLATE" ]] || die "bundled defaults missing at $TEMPLATE"

resolve_root

case "$USER_CONFIG" in
  '${user_config.'*) USER_CONFIG="" ;;
  *) [[ -n "${USER_CONFIG//[[:space:]]/}" ]] || USER_CONFIG="" ;;
esac
USER_STATE=absent
USER_JSON=""
if [[ -n "$USER_CONFIG" ]]; then
  if USER_JSON="$(printf '%s' "$USER_CONFIG" | jqr -c -s -e 'if length == 1 and (.[0] | type) == "object" then {file_names: (.[0] | if (.file_names | type) == "object" then .file_names else . end | del(."$schema"))} else error("not one object") end' 2>/dev/null)"; then
    USER_STATE=present
  else
    USER_STATE=invalid
    USER_JSON=""
  fi
fi

# shellcheck source=../lib/config-root.sh
. "$SCRIPT_DIR/../lib/config-root.sh"
ROOT_CLASS="$(HOME="$USER_HOME_DIR" config_root_classify "$ROOT")"
TEAM_YAML=""
PERSONAL_YAML=""
LAYER_SKIP=""
if [[ "$ROOT_CLASS" != repo ]]; then
  LAYER_SKIP="not-applicable: $ROOT_CLASS root"
else
  CONVENTION_HOME="$(layer_yaml_home "$ROOT" 2>&1)" || die "$CONVENTION_HOME"
  TEAM_YAML="$ROOT/$CONVENTION_HOME/docs-naming.yaml"
  PERSONAL_YAML="$ROOT/$CONVENTION_HOME/docs-naming.local.yaml"
fi

if [[ "$ACTION" = paths ]]; then
  printf 'userConfig\tfile_names\t%s\n' "$USER_STATE"
  for name in team personal-override; do
    path="$TEAM_YAML"
    [[ "$name" = team ]] || path="$PERSONAL_YAML"
    if [[ -n "$LAYER_SKIP" ]]; then
      printf '%s\t-\t%s\n' "$name" "$LAYER_SKIP"
    elif [[ -f "$path" ]]; then
      printf '%s\t%s\tpresent\n' "$name" "$path"
    else
      printf '%s\t%s\tabsent\n' "$name" "$path"
    fi
  done
  exit 0
fi

read_layer() {
  layer_name="$1"
  layer_path="$2"
  [[ -n "$layer_path" ]] || return 0
  [[ -f "$layer_path" ]] || return 0
  [[ -r "$layer_path" ]] || die "$layer_name layer is not readable: $layer_path"
  if ! layer_json="$(layer_yaml_to_json "$layer_path" 2>&1)"; then
    die "$layer_name layer is not valid YAML ($layer_json): $layer_path"
  fi
  printf '%s' "$layer_json"
}

BUNDLED_JSON="$(jqr -e . "$TEMPLATE" 2>/dev/null)" || die "bundled defaults are not valid JSON: $TEMPLATE"
TEAM_JSON="$(read_layer team "$TEAM_YAML")" || exit $?
PERSONAL_JSON="$(read_layer personal-override "$PERSONAL_YAML")" || exit $?

if [[ "$ACTION" = resolve && "$USER_STATE" == invalid ]]; then
  printf "resolve-config: WARN: the docs-naming plugin's file_names userConfig option is not one JSON object and is ignored: %s\n" "$USER_CONFIG" >&2
fi

MERGED="$(
  printf '%s\n' "$BUNDLED_JSON" "${USER_JSON:-null}" "${TEAM_JSON:-null}" "${PERSONAL_JSON:-null}" |
    jqr -s -c --argjson schema "$SCHEMA" --arg nearest "$NEAREST_WINS" --arg team_only "$TEAM_ONLY" --arg order "$KEY_ORDER" '
      def listed($words): . as $k | $words | split(" ") | index([$k]) != null;
      def stamp($key; $layer):
        if $key == "tiers" and type == "array"
        then map(if type == "object" then . + {_layer: $layer} else . end) else . end;
      def append_new($more):
        . + $more | reduce .[] as $x ([]; if (map(tojson) | index($x | tojson)) then . else . + [$x] end);
      .[0].file_names as $bundled
      | {userConfig: .[1], team: .[2], "personal-override": .[3]} as $layers
      | ([("userConfig", "team", "personal-override") as $l | (($layers[$l].file_names // {}) | keys[]) | select(listed($order) | not)
          | "!inert:\(.)\t\($l)\tunknown-key\n"] | add // "") as $unknown
      | reduce ($order | split(" "))[] as $k ({doc: {schema: $schema, file_names: {}}, provenance: "", inert: $unknown};
          ($k | listed($nearest)) as $near
          | (reduce ((if $near then ["userConfig", "team"] else ["team", "userConfig"] end) + ["personal-override"])[] as $l
              ({value: ($bundled[$k] | stamp($k; "bundled")), from: "bundled", inert: ""};
                $layers[$l].file_names as $f
                | if ($f | type) != "object" or ($f | has($k) | not) then .
                  elif $l != "team" and ($k | listed($team_only)) then .inert += "!inert:\($k)\t\($l)\tteam-layer-only\n"
                  else
                    ($f[$k] | stamp($k; $l)) as $incoming
                    | .value as $value
                    | .value = (if $near or $l == "team" or $value == null then $incoming
                        else try ($value | append_new($incoming))
                          catch ("jq: error: \(.)\nresolve-config: cannot merge key \u0027\($k)\u0027 from the \($l) layer\n" | halt_error(2)) end)
                    | .from += ",\($l)"
                  end)) as $r
          | .doc.file_names[$k] = $r.value
          | .provenance += "\($k)\t\($r.from)\n"
          | .inert += $r.inert)'
)" || exit 2

case "$ACTION" in
  resolve)
    printf '%s' "$MERGED" | jqr .doc
    ;;
  layers)
    printf '%s' "$MERGED" | jqr -j '.provenance, .inert'
    ;;
  *)
    die "unreachable action '$ACTION'"
    ;;
esac
