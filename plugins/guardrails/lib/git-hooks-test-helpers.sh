# shellcheck shell=bash

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

git_fixture_init() {
  git init -q -b main "$1"
  git -C "$1" config user.name t
  git -C "$1" config user.email t@example.invalid
}

git_fixture_origin() {
  git init -q --bare -b main "$2"
  git -C "$1" remote add origin "$2"
  git -C "$1" push -q --no-verify origin main 2>/dev/null
  git -C "$1" remote set-head origin main >/dev/null
}

expect_entry_installed() {
  local entry="$1" status asset
  status="$(node "${INSTALL:?}" copy --scope local --entry "$entry" --repo "${REPO:?}")"
  expect "the vendored installer installs the entry" "[{\"entry\":\"$entry\",\"status\":\"installed\"}]" "$status"
  while IFS= read -r asset; do
    expect "the $asset asset is installed beside the copy" yes \
      "$(cmp -s "${PLUGIN:?}/$asset" "${REPO:?}/.git/hooks/guardrails/${asset##*/}" && echo yes)"
  done < <(jq -r --arg entry "$entry" '.entries[] | select(.name == $entry) | .assets[]' "${HERE:?}/entries.json")
}

expect_entry_verified() {
  expect "verify reports the entry ok" "ok	$1" \
    "$(node "${INSTALL:?}" verify --repo "${REPO:?}" | grep "$1")"
}
