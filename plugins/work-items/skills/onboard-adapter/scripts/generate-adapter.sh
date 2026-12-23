#!/usr/bin/env bash
# shellcheck disable=SC2034  # the @@KEY@@ substitution values are read by name via ${!k} in render(); ShellCheck cannot see indirect expansion
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_DIR="$SCRIPT_DIR/templates"
SEAM_DIR="${WIT_SEAM_DIR:-${SCRIPT_DIR%/*/*/*}/tools/work-item-tracker}"

readonly EX_USAGE=2
readonly EX_SPEC=3

SHEBANG='#!/usr/bin/env bash'

readonly ADAPTER_VERBS=(
  create-item get-item claim renew-lease release reclaim link-blocks
  add-sub-item list-items list-sub-items label-provenance set-fields set-labels set-native-status get-field-options get-statuses
  change-link add-recurrence put-artifact list-artifacts get-artifact link-relates unlink-relates list-relates capabilities
)
readonly FEATURE_KEYS=(cross_repo_edges sub_items leases labels)
readonly LIMIT_KEYS=(sub_items_per_parent sub_item_depth dependencies_per_type list_items_max)

die_usage() {
  printf 'generate-adapter.sh: %s\n' "$1" >&2
  printf 'usage: generate-adapter.sh --spec <file> [--out-root <dir>] [--force] [--dry-run]\n' >&2
  exit "$EX_USAGE"
}

die_spec() {
  printf 'generate-adapter.sh: invalid spec: %s\n' "$1" >&2
  exit "$EX_SPEC"
}

SPEC=""
OUT_ROOT=""
FORCE=0
DRY_RUN=0

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'TXT'
Generate a consumer-owned work-item tracker adapter from an adapter spec.

Usage: generate-adapter.sh --spec <file> [--out-root <dir>] [--force] [--dry-run]
  --spec      the adapter spec JSON (see reference/adapter-spec.md)
  --out-root  repo root to generate into; default $CLAUDE_PROJECT_DIR, else the git toplevel
  --force     overwrite existing generated files (refuses without it)
  --dry-run   report what would be written, write nothing
  --help      print this help

Exit 0 generated; 2 usage error; 3 invalid spec.
TXT
  exit 0
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --spec)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--spec needs a non-empty value"
      SPEC="$2"
      shift 2
      ;;
    --out-root)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--out-root needs a non-empty value"
      OUT_ROOT="$2"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    *)
      die_usage "unknown argument: $1"
      ;;
  esac
done

[[ -n "$SPEC" ]] || die_usage "--spec is required"
[[ -f "$SPEC" ]] || die_usage "spec not found: $SPEC"
command -v jq >/dev/null 2>&1 || die_usage "prerequisite missing: jq"

if [[ -z "$OUT_ROOT" ]]; then
  OUT_ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}"
fi
[[ -n "$OUT_ROOT" ]] || die_usage "no --out-root and no repo root to anchor at (set CLAUDE_PROJECT_DIR or run inside a git repo)"
[[ -d "$OUT_ROOT" ]] || die_usage "--out-root is not a directory: $OUT_ROOT"

SPEC_JSON="$(jq -c . "$SPEC" 2>/dev/null)" || die_spec "not valid JSON"

sget() { jq -r "$1 // empty" <<<"$SPEC_JSON"; }

SPEC_VERSION="$(sget '.spec_version')"
[[ "$SPEC_VERSION" == "1.0" ]] ||
  die_spec "spec_version must be \"1.0\" (found: ${SPEC_VERSION:-none})"

PROVIDER="$(sget '.provider')"
[[ "$PROVIDER" =~ ^[a-z][a-z0-9-]{0,31}$ ]] ||
  die_spec "provider must match ^[a-z][a-z0-9-]{0,31}\$ (found: ${PROVIDER:-none})"

PROVIDER_FUNC="${PROVIDER//-/_}"
PROVIDER_UPPER="$(tr '[:lower:]' '[:upper:]' <<<"$PROVIDER_FUNC")"
CONFIG_KEY="$PROVIDER_FUNC"

DISPLAY_NAME="$(sget '.display_name')"
[[ -n "$DISPLAY_NAME" ]] || die_spec "display_name is required"
[[ "$DISPLAY_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._/+-]*$ ]] ||
  die_spec "display_name must be letters, digits, spaces, and . _ / + - only, starting alphanumeric (found: $DISPLAY_NAME) — it is substituted literally into generated shell, including a double-quoted expansion where \$(…) would execute"

BASE_PATH="$(sget '.api.base_path')"
[[ "$BASE_PATH" =~ ^(/[A-Za-z0-9._~-]+)*$ ]] ||
  die_spec "api.base_path must be empty or a slash-led path of [A-Za-z0-9._~-] segments (found: $BASE_PATH)"

HOST_SUFFIX="$(sget '.api.host_suffix')"
[[ -z "$HOST_SUFFIX" || "$HOST_SUFFIX" =~ ^\.[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] ||
  die_spec "api.host_suffix must be empty or a dot-led domain suffix (found: $HOST_SUFFIX)"

AUTH_SCHEME="$(sget '.api.auth_scheme')"
case "$AUTH_SCHEME" in
  bearer | token | basic | raw) ;;
  *) die_spec "api.auth_scheme must be one of: bearer, token, basic, raw (found: ${AUTH_SCHEME:-none})" ;;
esac

SCOPE_PATTERN="$(jq -r '.api.scope_pattern // "^[A-Za-z0-9][A-Za-z0-9._/-]*$"' <<<"$SPEC_JSON")"
[[ "$SCOPE_PATTERN" == ^* && "$SCOPE_PATTERN" == *\$ ]] ||
  die_spec "api.scope_pattern must be anchored at both ends (^…\$) — an unanchored pattern accepts a conforming prefix of a hostile value"

SAMPLE_SCOPE="$(sget '.api.sample_scope')"
[[ -n "$SAMPLE_SCOPE" ]] || die_spec "api.sample_scope is required (it seeds the generated fixtures)"
[[ "$SAMPLE_SCOPE" =~ ^[A-Za-z0-9][A-Za-z0-9._~/-]*$ ]] ||
  die_spec "api.sample_scope must be letters, digits, and . _ ~ / - only, starting alphanumeric (found: $SAMPLE_SCOPE) — it is substituted literally into generated shell, including a double-quoted argument where \$(…) would execute and a \" would break out"
[[ "$SAMPLE_SCOPE" =~ $SCOPE_PATTERN ]] ||
  die_spec "api.sample_scope '$SAMPLE_SCOPE' does not match api.scope_pattern '$SCOPE_PATTERN'"

SAMPLE_ENV="$(jq -r --arg d "WIT_${PROVIDER_UPPER}_TOKEN" '.api.auth_env_example // $d' <<<"$SPEC_JSON")"
[[ "$SAMPLE_ENV" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
  die_spec "api.auth_env_example must be a valid env var name (found: $SAMPLE_ENV)"

default_sample_host="tracker.example.com"
[[ -z "$HOST_SUFFIX" ]] || default_sample_host="example$HOST_SUFFIX"
SAMPLE_HOST="$(jq -r --arg d "$default_sample_host" '.api.sample_host // $d' <<<"$SPEC_JSON")"
[[ "$SAMPLE_HOST" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] ||
  die_spec "api.sample_host must be a bare hostname (found: $SAMPLE_HOST)"
if [[ -n "$HOST_SUFFIX" && "$SAMPLE_HOST" != *"$HOST_SUFFIX" ]]; then
  die_spec "api.sample_host '$SAMPLE_HOST' is not under api.host_suffix '$HOST_SUFFIX' — the generated fixture would fail its own guard"
fi

spec_error="$(jq -r --arg verbs "${ADAPTER_VERBS[*]}" --arg features "${FEATURE_KEYS[*]}" --arg limits "${LIMIT_KEYS[*]}" '
  def booleans($section; $keys): .[$section] as $values | $keys[]
    | (try ($values[.] | type) catch "absent") as $got | select($got != "boolean")
    | "\($section)[\"\(.)\"] must be present and boolean (found: \($got))";
  ($verbs | split(" ")) as $known
  | first(
      booleans("verbs"; $known),
      ((.verbs | keys - $known) | select(length > 0) | "verbs carries keys outside the adapter surface: \(tojson)"),
      (select(.verbs.capabilities | not) | "verbs[\"capabilities\"] must be true — the core reads the manifest to decide whether any other verb is attempted"),
      booleans("features"; $features | split(" ")),
      (.limits as $values | $limits | split(" ")[]
        | . as $k | if (try ($values | has($k)) catch false) | not
          then "limits[\"\(.)\"] must be present (a non-negative integer, or null for no provider-enforced ceiling)"
          elif $values[.] | . == null or (type == "number" and . >= 0 and floor == .) then empty
          else "limits[\"\(.)\"] must be a non-negative integer, or null for no provider-enforced ceiling" end),
      (select(.deferrals // [] | type != "array" or any(type != "string")) | "deferrals must be an array of strings")
    )' <<<"$SPEC_JSON")" || die_spec "the verbs, features, limits or deferrals could not be read"
[[ -z "$spec_error" ]] || die_spec "$spec_error"

if grep -q '@@' <<<"$SPEC_JSON"; then
  die_spec "spec contains the placeholder delimiter '@@' — remove it; it is reserved by the templates"
fi

SPEC_VALUES=$'\n'"$(jq -r '. as $spec | $ARGS.positional[] as $path | ($path / ".") as [$group, $key] | "\($path)\t\($spec[$group][$key])"' \
  --args "${ADAPTER_VERBS[@]/#/verbs.}" "${FEATURE_KEYS[@]/#/features.}" "${LIMIT_KEYS[@]/#/limits.}" <<<"$SPEC_JSON" | tr -d '\r')"$'\n'
spec_value() {
  local rest="${SPEC_VALUES#*$'\n'"$1"$'\t'}"
  printf '%s\n' "${rest%%$'\n'*}"
}
verb_declared() { spec_value "verbs.$1"; }
feature_declared() { spec_value "features.$1"; }
limit_of() { spec_value "limits.$1"; }

check_coherence() {
  local bad="" v

  for v in claim renew-lease release reclaim; do
    if [[ "$(verb_declared "$v")" == "true" && "$(feature_declared leases)" != "true" ]]; then
      bad+=$'\n'"  verbs[\"$v\"]=true but features.leases=false"
    fi
  done
  if [[ "$(feature_declared leases)" == "true" ]]; then
    for v in claim renew-lease reclaim; do
      [[ "$(verb_declared "$v")" == "true" ]] ||
        bad+=$'\n'"  features.leases=true but verbs[\"$v\"]=false (the lease protocol needs all three)"
    done
  fi

  for v in add-sub-item list-sub-items; do
    if [[ "$(verb_declared "$v")" == "true" && "$(feature_declared sub_items)" != "true" ]]; then
      bad+=$'\n'"  verbs[\"$v\"]=true but features.sub_items=false"
    fi
  done
  if [[ "$(feature_declared sub_items)" != "true" && "$(limit_of sub_items_per_parent)" != "0" ]]; then
    bad+=$'\n'"  features.sub_items=false but limits.sub_items_per_parent=$(limit_of sub_items_per_parent) (a ceiling on something declared unsupported; use 0)"
  fi
  if [[ "$(feature_declared sub_items)" == "true" && "$(limit_of sub_items_per_parent)" == "0" ]]; then
    bad+=$'\n'"  features.sub_items=true but limits.sub_items_per_parent=0 (no container could hold a child; use null for no ceiling)"
  fi

  verb_limit() {
    local limit
    limit="$(limit_of "$2")"
    if [[ "$(verb_declared "$1")" == "true" ]]; then
      [[ "$limit" != "0" ]] || bad+=$'\n'"  verbs[\"$1\"]=true but limits.$2=0 ($3)"
    else
      [[ "$limit" == "0" ]] || bad+=$'\n'"  verbs[\"$1\"]=false but limits.$2=$limit (use 0)"
    fi
  }
  verb_limit list-items list_items_max "pagination must have a real ceiling; use null only if the provider truly returns everything"
  verb_limit link-blocks dependencies_per_type "use null when the provider enforces no ceiling"

  if [[ -n "$bad" ]]; then
    printf 'generate-adapter.sh: incoherent spec — the manifest would misdescribe the adapter:%s\n' "$bad" >&2
    printf '  the capabilities manifest is what the core routes on; declare only what the provider can honestly do\n' >&2
    exit "$EX_SPEC"
  fi
}
check_coherence

if [[ "$(verb_declared list-items)" != "true" ]]; then
  printf 'generate-adapter.sh: note: verbs["list-items"]=false, so list-frontier can never succeed for this provider (exit 6 at the capability gate). Intentional for a consume-only adapter.\n' >&2
fi

SEAM_JSON_LIB="$SEAM_DIR/lib/json.sh"
[[ -f "$SEAM_JSON_LIB" ]] ||
  die_usage "seam lib not found: $SEAM_JSON_LIB (set WIT_SEAM_DIR)"
# shellcheck source=plugins/work-items/tools/work-item-tracker/lib/json.sh
source "$SEAM_JSON_LIB"
SCHEMA_VERSION="$WIT_SCHEMA_VERSION"

SEAM_ID_LIB="$SEAM_DIR/lib/id.sh"
[[ -f "$SEAM_ID_LIB" ]] ||
  die_usage "seam lib not found: $SEAM_ID_LIB (set WIT_SEAM_DIR)"
# shellcheck source=plugins/work-items/tools/work-item-tracker/lib/id.sh
source "$SEAM_ID_LIB"

if [[ "$SAMPLE_SCOPE" == */* && "$SAMPLE_SCOPE" != */*/* ]]; then
  default_sample_id="$PROVIDER:$SAMPLE_SCOPE#12"
else
  default_sample_id="$PROVIDER:$SAMPLE_HOST/$SAMPLE_SCOPE#12"
fi
SAMPLE_ID="$(jq -r --arg d "$default_sample_id" '.api.sample_id // $d' <<<"$SPEC_JSON")"
[[ "$SAMPLE_ID" =~ $WIT_ID_REGEX ]] ||
  die_spec "api.sample_id '$SAMPLE_ID' is not a well-formed id (<provider>:<owner>/<repo>#<n>) — set api.sample_id explicitly when neither host nor scope yields one"
[[ "${BASH_REMATCH[1]}" == "$PROVIDER" ]] ||
  die_spec "api.sample_id '$SAMPLE_ID' names provider '${BASH_REMATCH[1]}', not '$PROVIDER'"
SAMPLE_ID_NUMBER="${SAMPLE_ID##*#}"

if [[ -n "$HOST_SUFFIX" ]]; then
  HOST_SUFFIX_DOC="\`$HOST_SUFFIX\` (the provider's own domain)"
  HOST_PIN_POSTURE="pinned in code to \`$HOST_SUFFIX\`. A binding naming a host outside it is refused unless \`allow_custom_domain\` is set."
else
  HOST_SUFFIX_DOC="none — $DISPLAY_NAME is self-hosted, so there is no vendor domain to pin against"
  HOST_PIN_POSTURE="**no code-level pin.** $DISPLAY_NAME is self-hosted, so no vendor domain exists to pin against; the host is bare-hostname-validated and HTTPS-only, and the remaining defense is that \`host\` lives in a tracked, review-gated file. Set \`config.$CONFIG_KEY.host_suffix\` in your binding to pin it to your own instance — recommended."
fi

AUTH_CONFIG_READ=""
AUTH_CONFIG_REQUIRE=""
AUTH_EXPORT_EXTRA=""
SAMPLE_AUTH_EXTRA=""
SAMPLE_AUTH_EXTRA_DOC=""
AUTH_DOC_ROW=""
AUTH_CONFORMANCE_REQUIRE=""
AUTH_CONFORMANCE_JQARG=""
CONFORMANCE_AUTH_EXTRA=""

AUTH_HELPERS=""
emit_auth_header() {
  AUTH_HELPERS+="
# wit_${PROVIDER_FUNC}_auth_header — the Authorization header line. Built here and fed
# to curl through the stdin config, so the credential never reaches argv.$1
wit_${PROVIDER_FUNC}_auth_header() {
  local token
  token=\"\$(wit_${PROVIDER_FUNC}_token)\" || exit \"\$?\"
  printf 'Authorization: ${2:-}%s' \"${3:-\$token}\"
}
"
}

case "$AUTH_SCHEME" in
  raw)
    AUTH_DESCRIPTION="a $DISPLAY_NAME API key sent as the bare \`Authorization\` value, with no scheme word"
    AUTH_HEADER_EXPECT="\"Authorization: \$SECRET\""
    emit_auth_header " This provider
# takes the key as the bare header value: no scheme word, and no leading space."
    ;;
  bearer | token)
    scheme_word="Bearer"
    [[ "$AUTH_SCHEME" == "token" ]] && scheme_word="token"
    AUTH_DESCRIPTION="a $DISPLAY_NAME API token sent as \`Authorization: $scheme_word <token>\`"
    AUTH_HEADER_EXPECT="\"Authorization: $scheme_word \$SECRET\""
    emit_auth_header "" "$scheme_word "
    ;;
  basic)
    AUTH_DESCRIPTION="HTTP Basic — the account identity from \`config.$CONFIG_KEY.auth_user\` plus an API token"
    AUTH_HEADER_EXPECT="\"Authorization: Basic \$(printf '%s' \"ci@example.invalid:\$SECRET\" | base64 | tr -d '\\n')\""
    AUTH_CONFIG_READ="  WIT_${PROVIDER_UPPER}_AUTH_USER=\"\$(jq -r '.config.$CONFIG_KEY.auth_user // empty' <<<\"\$ejson\")\""
    AUTH_CONFIG_REQUIRE="  [[ -n \"\$WIT_${PROVIDER_UPPER}_AUTH_USER\" ]] || missing+=\" config.$CONFIG_KEY.auth_user\""
    AUTH_EXPORT_EXTRA=" WIT_${PROVIDER_UPPER}_AUTH_USER"
    SAMPLE_AUTH_EXTRA=',"auth_user":"ci@example.invalid"'
    # shellcheck disable=SC2016  # $au is a jq variable
    CONFORMANCE_AUTH_EXTRA=',"auth_user":$au'
    AUTH_CONFORMANCE_REQUIRE="  local auth_user
  auth_user=\"\${WIT_CONFORMANCE_${PROVIDER_UPPER}_AUTH_USER:?set WIT_CONFORMANCE_${PROVIDER_UPPER}_AUTH_USER to the throwaway account identity for HTTP Basic; the token half stays in the credential env var}\"
"
    # shellcheck disable=SC2016  # emitted verbatim
    AUTH_CONFORMANCE_JQARG=' --arg au "$auth_user"'
    SAMPLE_AUTH_EXTRA_DOC=",
      \"auth_user\": \"you@example.com\""
    AUTH_DOC_ROW="
| \`auth_user\` | yes | Account identity for HTTP Basic. The token half stays in the env var above. |"
    AUTH_HELPERS="
# wit_${PROVIDER_FUNC}_b64 <text> — single-line base64, portable across coreutils
# (-w0) and BSD/macOS base64 (no -w flag).
wit_${PROVIDER_FUNC}_b64() {
  if printf '%s' \"\$1\" | base64 -w0 2>/dev/null; then return 0; fi
  printf '%s' \"\$1\" | base64 | tr -d '\\n'
}
"
    emit_auth_header "" "Basic " "\$(wit_${PROVIDER_FUNC}_b64 \"\$WIT_${PROVIDER_UPPER}_AUTH_USER:\$token\")"
    ;;
  *)
    die_spec "unreachable auth scheme: $AUTH_SCHEME"
    ;;
esac

usage_args_for() {
  case "$1" in
    create-item) printf -- '--title <t> [--body <b>] [--labels a,b] [--type <name>] [--parent <id>] [--blocked-by <id>[,<id>]] [--repo <o>/<r>]' ;;
    get-item) printf -- '<id>' ;;
    claim) printf -- '<id> [--ttl-hours <n>] [--ttl-minutes <n>] [--session-id <s>]' ;;
    renew-lease | release) printf -- '<id> --lease-comment-id <n>' ;;
    reclaim) printf -- '<id>' ;;
    link-blocks) printf -- '<id> --blocked-by <id>' ;;
    add-sub-item) printf -- '<id> --parent <id>' ;;
    list-items) printf -- '[--state open|closed|all] [--repo <o>/<r>]' ;;
    list-sub-items) printf -- '<parent-id> [--state open|closed|all]' ;;
    label-provenance) printf -- '<id> --label <name> [--label <name> ...]' ;;
    set-fields) printf -- '<id> --field <field-id>=<option-id> [--field <field-id>=<option-id> ...]' ;;
    set-labels) printf -- '<id> [--add <a,b>] [--remove <c,d>]' ;;
    set-native-status) printf -- '<id> --status <name>' ;;
    get-field-options) printf -- '--field <name-or-id> [--repo <o>/<r>]' ;;
    get-statuses) printf -- '--field <name> <id>...' ;;
    change-link) printf -- '(<id> | --branch-ref <ref>) [--repo <o>/<r>]' ;;
    add-recurrence) printf -- '<id> --source-link <url> --note <text>' ;;
    put-artifact) printf -- '<id> (--body-file <path> | --body <text> | --url <url>) [--name <name>] [--type generic|plan|embedded_html] [--artifact <number>]' ;;
    list-artifacts) printf -- '<id> [--type generic|plan|link|embedded_html] [--limit <n>]' ;;
    get-artifact) printf -- '<id> (--artifact <number> | --name <name>) [--version <n>] [--versions]' ;;
    link-relates | unlink-relates) printf -- '<id> --related-to <id>' ;;
    list-relates) printf -- '<id>' ;;
    *) printf -- '' ;;
  esac
}

mapping_note_for() {
  case "$1" in
    create-item) printf 'Create an item and emit the normalized item object. --type is the native type name; where the provider has no type registry, echo it back rather than inventing one. --blocked-by is comma-separated and each edge must actually be written, not silently dropped.' ;;
    get-item) printf 'Fetch one item and emit the normalized item object. This verb is authoritative for parent_id — list surfaces may omit parent linkage, this one may not.' ;;
    claim) printf 'Acquire the lease (CONTRACT.md "Lease protocol"): assignee PLUS a lease record. A lost race is exit 7, never a silent overwrite of another holder.' ;;
    renew-lease) printf 'Bump renewed_at on the lease identified by --lease-comment-id. A comment belonging to another item is exit 7.' ;;
    release) printf 'Supersede the caller'"'"'s own live lease in place, before its TTL elapses. Another item'"'"'s lease, another login'"'"'s lease, or a stale handle under a newer claim is exit 7 with nothing written. An already-ended lease is a no-op: released=false, exit 0. Never touch assignees (CONTRACT.md "Release").' ;;
    reclaim) printf 'Release a lease whose TTL has expired. Emit reclaimed=false with a reason when the lease is still live — reclaiming a live lease is the one thing this verb must never do.' ;;
    link-blocks) printf 'Write a blocked-by edge. Hitting the provider ceiling is exit 7 with the ceiling named on stderr.' ;;
    add-sub-item) printf 'Link the item as a child of --parent. Depth and per-parent ceilings are exit 7 with the ceiling named.' ;;
    list-items) printf 'Return raw candidates in the {items:[…]} envelope. Pagination is explicit: fetch up to limits.list_items_max from capabilities.json, never a client default — a silent truncation at some library default makes the frontier lie about what is available. Put --state in the provider query, never in a filter after the fetch, so the ceiling counts only matching items. Emit created_at on every item (CONTRACT.md "JSON output contract"), normalized with the seam lib'"'"'s wit_utc_ts jq helper.' ;;
    list-sub-items) printf 'Return the raw children of <parent-id> in the {items:[…]} envelope, each parent_id set to the container. Keep closed children — the closed-children invariant check needs them. A parent with no children is an empty array, never an error.' ;;
    set-labels) printf 'Add and/or remove labels on an existing item, emitting {schema_version, id, added, removed, labels}. Used by core set-status when status-storage reports labels.' ;;
    change-link) printf 'Offline, never call the provider: emit the change-link object (CONTRACT.md "Change links") with wit_emit_change_link: closes (empty for null when a merge closes nothing on this provider), refs, branch_ref. With --branch-ref, qualify the branch token into an id, exit 2 when it cannot. Declare change_link.branch_pattern in the spec so the manifest carries the branch grammar.' ;;
    add-recurrence) printf 'Record the source link and the note on the item with wit_recurrence_marker, from the seam lib'"'"'s recurrence.sh. When the item already carries a marker for the same link (wit_recurrence_has_link), write nothing and emit recorded=false, exit 0.' ;;
    *) printf 'Emit this verb'"'"'s contract result shape.' ;;
  esac
}

# shellcheck disable=SC2016  # $#/$1/$2 belong to the GENERATED script
opt_loop() {
  printf 'while [[ $# -gt 0 ]]; do\n  case "$1" in\n'
  local opt flag assign positional=""
  for opt in "$@"; do
    flag="${opt%%[+!=]*}"
    case "${opt#"$flag"}" in
      '!='*)
        printf '  --%s)\n    %s=1\n    shift\n    ;;\n' "$flag" "${opt#*=}"
        continue
        ;;
      '+='*) assign="${opt#*=}"'+=("$2")' ;;
      *) assign="${opt#*=}"'="$2"' ;;
    esac
    if [[ -z "$flag" ]]; then
      positional="${opt#*=}"
      continue
    fi
    printf '  --%s)\n    [[ $# -ge 2 ]] || wit_usage_error "--%s needs a value"\n    %s\n    shift 2\n    ;;\n' \
      "$flag" "$flag" "$assign"
  done
  if [[ -n "$positional" ]]; then
    printf '  -*) wit_usage_error "unexpected argument: $1" ;;\n  *)\n    %s+=("$1")\n    shift\n    ;;\n' "$positional"
  else
    printf '  *) wit_usage_error "unexpected argument: $1" ;;\n'
  fi
  printf '  esac\ndone\n'
}

id_head() {
  cat <<EOF
$1="\${1:-}"
[[ -n "\$$1" ]] || wit_usage_error "\$USAGE"
shift
EOF
}

require_id() {
  cat <<EOF
wit_require_${PROVIDER_FUNC}_id "\$$1" || wit_usage_error "not a @@PROVIDER@@ item id: \$$1"
EOF
}

no_more_args() {
  printf '%s\n' "[[ \$# -eq 0 ]] || wit_usage_error \"unexpected argument: \$1\""
}

require_flag() {
  printf '%s\n' "[[ -n \"\$$1\" ]] || wit_usage_error \"--$2 is required\""
}

number_check() {
  printf '%s\n' "[[ -z \"\$$1\" || \"\$$1\" =~ ^[1-9][0-9]*\$ ]] || wit_usage_error \"--$2 must be a positive integer\""
}

type_check() {
  cat <<EOF
case "\$TYPE" in
"" | ${1//, / | }) ;;
*) wit_usage_error "--type must be one of: $1" ;;
esac
EOF
}

state_check() {
  cat <<EOF
case "\$STATE" in
open | closed | all) ;;
*) wit_usage_error "--state must be one of: open, closed, all" ;;
esac
EOF
}

parse_block_for() {
  local verb="$1"
  case "$verb" in
    get-item | reclaim | list-relates)
      id_head ID
      no_more_args
      require_id ID
      ;;
    claim)
      id_head ID
      printf 'TTL_HOURS=""\nTTL_MINUTES=""\nSESSION_ID=""\n'
      opt_loop ttl-hours=TTL_HOURS ttl-minutes=TTL_MINUTES session-id=SESSION_ID
      require_id ID
      cat <<EOF
[[ -z "\$TTL_HOURS" || "\$TTL_HOURS" =~ ^[0-9]+\$ ]] || wit_usage_error "--ttl-hours must be a non-negative integer"
[[ -z "\$TTL_MINUTES" || "\$TTL_MINUTES" =~ ^[0-9]+\$ ]] || wit_usage_error "--ttl-minutes must be 0-59"
[[ -z "\$TTL_MINUTES" || "\$TTL_MINUTES" -le 59 ]] || wit_usage_error "--ttl-minutes must be 0-59"
EOF
      ;;
    renew-lease | release)
      id_head ID
      printf 'LEASE_COMMENT_ID=""\n'
      opt_loop lease-comment-id=LEASE_COMMENT_ID
      require_id ID
      cat <<EOF
[[ "\$LEASE_COMMENT_ID" =~ ^[0-9]+\$ ]] || wit_usage_error "--lease-comment-id is required and must be numeric"
EOF
      ;;
    add-recurrence)
      id_head ID
      printf 'SOURCE_LINK=""\nNOTE=""\n'
      opt_loop source-link=SOURCE_LINK note=NOTE
      require_id ID
      cat <<EOF
[[ "\$SOURCE_LINK" =~ ^https?://[^[:space:]]+\$ ]] || wit_usage_error "--source-link must be an http(s) URL with no whitespace"
[[ -n "\$NOTE" ]] || wit_usage_error "--note is required"
EOF
      ;;
    link-blocks | add-sub-item | link-relates | unlink-relates)
      local flag var
      case "$verb" in
        link-blocks) flag="blocked-by" var="BLOCKED_BY" ;;
        add-sub-item) flag="parent" var="PARENT" ;;
        *) flag="related-to" var="RELATED_TO" ;;
      esac
      id_head ID
      printf '%s=""\n' "$var"
      opt_loop "$flag=$var"
      require_id ID
      require_flag "$var" "$flag"
      require_id "$var"
      if [[ "$var" == "RELATED_TO" ]]; then
        printf '%s\n' "[[ \"\$ID\" != \"\$RELATED_TO\" ]] || wit_usage_error \"an item cannot relate to itself: \$ID\""
      fi
      ;;
    label-provenance)
      id_head ID
      printf 'LABELS=()\n'
      opt_loop label+=LABELS
      require_id ID
      cat <<EOF
[[ \${#LABELS[@]} -gt 0 ]] || wit_usage_error "at least one --label is required"
EOF
      ;;
    set-fields)
      id_head ID
      printf 'FIELDS=()\n'
      opt_loop field+=FIELDS
      require_id ID
      cat <<EOF
[[ \${#FIELDS[@]} -gt 0 ]] || wit_usage_error "at least one --field is required"
for field in "\${FIELDS[@]}"; do
  [[ "\$field" =~ ^[^=]+=.+\$ ]] || wit_usage_error "--field needs <field-id>=<option-id>"
done
EOF
      ;;
    set-labels)
      id_head ID
      printf 'ADD=""\nREMOVE=""\n'
      opt_loop add=ADD remove=REMOVE
      require_id ID
      cat <<EOF
[[ -n "\$ADD\$REMOVE" ]] || wit_usage_error "--add or --remove is required"
EOF
      ;;
    set-native-status)
      id_head ID
      printf 'STATUS=""\n'
      opt_loop status=STATUS
      require_id ID
      require_flag STATUS status
      cat <<EOF
[[ ! "\$STATUS" =~ ^[0-9]+\$ ]] || wit_usage_error "--status must be a status name, not a numeric id"
EOF
      ;;
    get-field-options)
      printf 'FIELD=""\nREPO=""\n'
      opt_loop field=FIELD repo=REPO
      require_flag FIELD field
      ;;
    get-statuses)
      printf 'FIELD=""\nIDS=()\n'
      opt_loop field=FIELD +=IDS
      require_flag FIELD field
      cat <<EOF
[[ \${#IDS[@]} -gt 0 ]] || wit_usage_error "at least one item id is required"
for id in "\${IDS[@]}"; do
  wit_require_${PROVIDER_FUNC}_id "\$id" || wit_usage_error "not a @@PROVIDER@@ item id: \$id"
done
EOF
      ;;
    put-artifact)
      id_head ID
      printf 'BODY_FILE=""\nBODY=""\nURL=""\nNAME=""\nTYPE=""\nARTIFACT=""\n'
      opt_loop body-file=BODY_FILE body=BODY url=URL name=NAME type=TYPE artifact=ARTIFACT
      require_id ID
      cat <<EOF
sources=0
for source in "\$BODY_FILE" "\$BODY" "\$URL"; do
  [[ -z "\$source" ]] || sources=\$((sources + 1))
done
[[ "\$sources" -eq 1 ]] || wit_usage_error "exactly one non-empty --body-file, --body or --url is required"
EOF
      type_check "generic, plan, embedded_html"
      number_check ARTIFACT artifact
      ;;
    list-artifacts)
      id_head ID
      printf 'TYPE=""\nLIMIT=""\n'
      opt_loop type=TYPE limit=LIMIT
      require_id ID
      type_check "generic, plan, link, embedded_html"
      number_check LIMIT limit
      ;;
    get-artifact)
      id_head ID
      printf 'ARTIFACT=""\nNAME=""\nVERSION=""\nVERSIONS=0\n'
      opt_loop artifact=ARTIFACT name=NAME version=VERSION 'versions!=VERSIONS'
      require_id ID
      number_check ARTIFACT artifact
      number_check VERSION version
      cat <<EOF
[[ -n "\$ARTIFACT\$NAME" ]] || wit_usage_error "--artifact or --name is required"
[[ -z "\$ARTIFACT" || -z "\$NAME" ]] || wit_usage_error "--artifact and --name are mutually exclusive"
EOF
      ;;
    create-item)
      cat <<EOF
TITLE=""
BODY=""
LABELS=""
TYPE=""
PARENT=""
BLOCKED_BY=""
REPO=""
EOF
      opt_loop title=TITLE body=BODY labels=LABELS type=TYPE parent=PARENT \
        blocked-by=BLOCKED_BY repo=REPO
      cat <<EOF
[[ -n "\$TITLE" ]] || wit_usage_error "--title is required"
[[ -z "\$PARENT" ]] || wit_require_${PROVIDER_FUNC}_id "\$PARENT" || wit_usage_error "not a @@PROVIDER@@ item id: \$PARENT"
EOF
      ;;
    list-items)
      cat <<EOF
STATE="open"
REPO=""
EOF
      opt_loop state=STATE repo=REPO
      state_check
      ;;
    list-sub-items)
      id_head PARENT_ID
      printf 'STATE="all"\n'
      opt_loop state=STATE
      require_id PARENT_ID
      state_check
      ;;
    change-link)
      cat <<EOF
wit_change_link_args "\$@"
[[ -z "\$WIT_CL_ID" ]] || wit_require_${PROVIDER_FUNC}_id "\$WIT_CL_ID" || wit_usage_error "not a @@PROVIDER@@ item id: \$WIT_CL_ID"
EOF
      ;;
    *) no_more_args ;;
  esac
}

QUOTED_CONTEXT_KEYS=" CONFIG_KEY DISPLAY_NAME HOST_SUFFIX PROVIDER PROVIDER_FUNC \
PROVIDER_UPPER SAMPLE_AUTH_EXTRA SAMPLE_HOST SAMPLE_SCOPE SCOPE_PATTERN USAGE_ARGS VERB "

quote_safe() {
  case "$QUOTED_CONTEXT_KEYS" in
    *" $1 "*)
      [[ "$2" != *\'* ]] ||
        die_spec "$1 must not contain a single quote — it is rendered inside a single-quoted shell string, and a quote there ends the string and makes the rest executable (value: $2)"
      ;;
    *) ;;
  esac
}

readonly RENDER_KEYS=(
  SHEBANG
  PROVIDER_UPPER PROVIDER_FUNC DISPLAY_NAME CONFIG_KEY
  HOST_SUFFIX_DOC HOST_PIN_POSTURE HOST_SUFFIX BASE_PATH SCOPE_PATTERN
  SAMPLE_AUTH_EXTRA_DOC SAMPLE_AUTH_EXTRA SAMPLE_SCOPE SAMPLE_HOST SAMPLE_ENV
  SAMPLE_ID_NUMBER SAMPLE_ID
  AUTH_CONFORMANCE_REQUIRE AUTH_CONFORMANCE_JQARG CONFORMANCE_AUTH_EXTRA
  AUTH_DESCRIPTION AUTH_CONFIG_READ AUTH_CONFIG_REQUIRE AUTH_EXPORT_EXTRA
  AUTH_HEADER_EXPECT AUTH_HELPERS AUTH_DOC_ROW PROVIDER
)

for k in "${RENDER_KEYS[@]}"; do
  quote_safe "$k" "${!k-}"
done

render() {
  local file="$1"
  shift
  local text
  text="$(cat "$file")"
  local k v
  while [[ $# -ge 2 ]]; do
    k="$1"
    v="$2"
    shift 2
    quote_safe "$k" "$v"
    text="${text//@@$k@@/$v}"
  done
  for k in "${RENDER_KEYS[@]}"; do
    v="${!k-}"
    text="${text//@@$k@@/$v}"
  done
  printf '%s\n' "$text"
}

ADAPTER_DIR="$OUT_ROOT/tools/work-item-tracker/adapters/$PROVIDER"
BINDINGS_DIR="$OUT_ROOT/tools/work-item-tracker/conformance/bindings"

WRITTEN=()
SKIPPED=()

emit() {
  local path="$1" content="$2" exec_bit="${3:-}"
  if [[ -e "$path" && $FORCE -eq 0 ]]; then
    SKIPPED+=("$path")
    return 0
  fi
  if [[ $DRY_RUN -eq 1 ]]; then
    WRITTEN+=("$path")
    return 0
  fi
  mkdir -p "$(dirname "$path")"
  printf '%s\n' "${content%$'\n'}" >"$path"
  [[ -n "$exec_bit" ]] && chmod +x "$path"
  WRITTEN+=("$path")
}

MANIFEST="$(jq -S --arg sv "$SCHEMA_VERSION" --arg p "$PROVIDER" \
  '{schema_version: $sv, provider: $p, verbs: .verbs, features: .features, limits: .limits} + (if .change_link then {change_link: .change_link} else {} end)' \
  <<<"$SPEC_JSON")"
emit "$ADAPTER_DIR/capabilities.json" "$MANIFEST"

emit "$ADAPTER_DIR/common.sh" "$(render "$TEMPLATE_DIR/common.sh.tmpl")"
emit "$ADAPTER_DIR/common.test.sh" "$(render "$TEMPLATE_DIR/common.test.sh.tmpl")" exec
emit "$ADAPTER_DIR/capabilities.sh" "$(render "$TEMPLATE_DIR/capabilities.sh.tmpl")" exec
emit "$ADAPTER_DIR/capabilities.test.sh" "$(render "$TEMPLATE_DIR/capabilities.test.sh.tmpl")" exec

for v in "${ADAPTER_VERBS[@]}"; do
  [[ "$v" == "capabilities" ]] && continue
  [[ "$(verb_declared "$v")" == "true" ]] || continue
  emit "$ADAPTER_DIR/$v.sh" "$(render "$TEMPLATE_DIR/verb.sh.tmpl" \
    VERB "$v" \
    USAGE_ARGS "$(usage_args_for "$v")" \
    MAPPING_NOTE "$(mapping_note_for "$v")" \
    PARSE_BLOCK "$(parse_block_for "$v")")" exec
done

emit "$BINDINGS_DIR/$PROVIDER.sh" "$(render "$TEMPLATE_DIR/conformance-binding.sh.tmpl")"

VERB_TABLE="| Verb | Declared | Status |"$'\n'"|---|---|---|"
for v in "${ADAPTER_VERBS[@]}"; do
  declared="$(verb_declared "$v")"
  if [[ "$v" == "capabilities" ]]; then
    status="generated, complete"
  elif [[ "$declared" == "true" ]]; then
    status="scaffold — provider mapping to write"
  else
    status="exit \`6\` at the capability gate"
  fi
  VERB_TABLE+=$'\n'"| \`$v\` | \`$declared\` | $status |"
done

DEFERRALS_SECTION=""
if [[ "$(jq -r '(.deferrals // []) | length' <<<"$SPEC_JSON")" != "0" ]]; then
  DEFERRALS_SECTION="## Recorded deferrals"$'\n\n'"Facts this adapter was built without, each carrying a config override so the adapter does not depend on guessing them. Settle them against a live instance and record the answers here."$'\n'
  while IFS= read -r d; do
    DEFERRALS_SECTION+=$'\n'"- $d"
  done < <(jq -r '(.deferrals // [])[]' <<<"$SPEC_JSON")
  DEFERRALS_SECTION+=$'\n'
fi

emit "$ADAPTER_DIR/README.md" "$(render "$TEMPLATE_DIR/README.md.tmpl" \
  VERB_TABLE "$VERB_TABLE" \
  DEFERRALS_SECTION "$DEFERRALS_SECTION")"

if [[ ${#WRITTEN[@]} -gt 0 ]]; then
  if [[ $DRY_RUN -eq 1 ]]; then
    printf 'Would write %d file(s):\n' "${#WRITTEN[@]}"
  else
    printf 'Wrote %d file(s):\n' "${#WRITTEN[@]}"
  fi
  printf '  %s\n' "${WRITTEN[@]}"
fi
if [[ ${#SKIPPED[@]} -gt 0 ]]; then
  printf 'Kept %d existing file(s) (re-run with --force to overwrite):\n' "${#SKIPPED[@]}" >&2
  printf '  %s\n' "${SKIPPED[@]}" >&2
fi

cat >&2 <<EOF

Next:
  1. bash $ADAPTER_DIR/common.test.sh
     The generated guards, already real and passing. Run them before editing anything.
  2. Fill in each PROVIDER MAPPING block, verb by verb, against your live instance.
     A verb you cannot map honestly gets verbs["<verb>"]=false in capabilities.json,
     not a partial implementation.
  3. bash $OUT_ROOT/tools/work-item-tracker/conformance/run-conformance.sh --binding $PROVIDER
     Needs a throwaway target — see $BINDINGS_DIR/$PROVIDER.sh.
EOF
