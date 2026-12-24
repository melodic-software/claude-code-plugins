# shellcheck shell=bash

HELPER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCHEMA="${HELPER_DIR%/*/*/*/*/*}/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
validate_schema() {
  local label="$1" payload="$2"
  if ! command -v check-jsonschema >/dev/null 2>&1 || [[ ! -f "$SCHEMA" ]]; then
    skip_case "$label (candidate-handoff/v1 schema): check-jsonschema or the schema file not found"
    return 0
  fi
  local tf="${TMP:?}/schema-check.json"
  printf '%s\n' "$payload" >"$tf"
  if check-jsonschema --schemafile "$SCHEMA" "$tf" >/dev/null 2>&1; then
    pass "$label (candidate-handoff/v1 schema valid)"
  else
    fail "$label (candidate-handoff/v1 schema valid)" "schema valid" "$(check-jsonschema --schemafile "$SCHEMA" "$tf" 2>&1)"
  fi
}
