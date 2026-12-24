#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

actions="${API_BUDGET_SCRIPT:?API_BUDGET_SCRIPT is required: run setup-api-budget first}"
actions="${actions%/*}/.."
analysis="$actions/check-static-analysis"

read_pin() {
  local tool=$1 file=$2 expression=$3 version
  version="$(sed -n "$expression" "$file" | head -n 1)" || version=""
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
    echo "::error::install-hook-linters.sh: $file holds no $tool version in the form this script reads. Fix: read the version from where ci-workflows now pins it. Not a fix: a second pin here." >&2
    exit 1
  }
  printf '%s' "$version"
}

require_version() {
  local tool=$1 version=$2 got
  got="$("$tool" --version)"
  [[ "$got" == *"$version"* ]] || {
    echo "::error::install-hook-linters.sh: $tool on PATH reports '$got', not the installed $version." >&2
    exit 1
  }
}

install_wheel() {
  local tool=$1 package=$2 version=$3
  python -m pip install --disable-pip-version-check --only-binary=:all: "$package==$version"
  require_version "$tool" "$version"
}

install_hadolint_windows() {
  local version=$1 bin asset=hadolint-windows-x86_64.exe release work
  release="https://github.com/hadolint/hadolint/releases/download/v$version"
  bin="${RUNNER_TEMP:?RUNNER_TEMP is required}/hadolint-bin"
  work="$(mktemp -d "$RUNNER_TEMP/hadolint.XXXXXXXX")"
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$work/$asset" "$release/$asset"
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$work/checksums.sha256" "$release/checksums.sha256"
  (cd "$work" && tr -d '\r' <checksums.sha256 | grep -E "[ *]$asset\$" | sha256sum -c -)
  mkdir -p "$bin"
  mv "$work/$asset" "$bin/hadolint.exe"
  chmod +x "$bin/hadolint.exe"
  require_version "$bin/hadolint.exe" "$version"
  if command -v cygpath >/dev/null 2>&1; then bin="$(cygpath -w "$bin")"; fi
  echo "$bin" >>"${GITHUB_PATH:?GITHUB_PATH is required}"
}

for tool in "$@"; do
  case "$tool" in
    zizmor)
      version="$(read_pin zizmor "$actions/zizmor/action.yml" '/^  version:/,/^  [a-z]/s/^    default: //p')"
      install_wheel zizmor zizmor "$version"
      ;;
    yamllint)
      version="$(read_pin yamllint "$analysis/tools/yamllint.mjs" 's/^const PINNED_YAMLLINT_VERSION = "\(.*\)";$/\1/p')"
      install_wheel yamllint yamllint "$version"
      ;;
    ast-grep)
      version="$(read_pin ast-grep "$analysis/tools/ast-grep.mjs" 's/^const PINNED_AST_GREP_VERSION = "\(.*\)";$/\1/p')"
      install_wheel ast-grep ast-grep-cli "$version"
      ;;
    hadolint)
      if [[ "${RUNNER_OS:?RUNNER_OS is required}" == Windows ]]; then
        version="$(read_pin hadolint "$analysis/install-hadolint.sh" 's/^version="\(.*\)"$/\1/p')"
        install_hadolint_windows "$version"
      else
        bash "$analysis/install-hadolint.sh"
      fi
      ;;
    *)
      echo "::error::install-hook-linters.sh: unknown linter $tool" >&2
      exit 2
      ;;
  esac
done
