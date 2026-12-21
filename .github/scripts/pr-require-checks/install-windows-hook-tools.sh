#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -gt 0 ]]; then
  joined=$(printf '%s|' "$@")
  pkg_regex="^(${joined%|})=="
else
  pkg_regex='^(ruff|pygments)=='
fi

runner_temp="${RUNNER_TEMP:?RUNNER_TEMP is required}"
github_path="${GITHUB_PATH:?GITHUB_PATH is required}"
goimports_version="${GOIMPORTS_VERSION:?GOIMPORTS_VERSION is required}"
shellcheck_cache_dir="${SHELLCHECK_CACHE_DIR:-}"

SHELLCHECK_VERSION=0.11.0
SHELLCHECK_ASSET="shellcheck-v${SHELLCHECK_VERSION}.zip"
SHELLCHECK_URL="https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/${SHELLCHECK_ASSET}"
SHELLCHECK_SHA256="8a4e35ab0b331c85d73567b12f2a444df187f483e5079ceffa6bda1faa2e740e"

install_shellcheck() {
  local bin="$runner_temp/shellcheck-bin"
  local archive=""
  mkdir -p "$bin"
  if [[ -n "$shellcheck_cache_dir" ]]; then
    local cache="${shellcheck_cache_dir/#'~/'/$HOME/}"
    mkdir -p "$cache"
    archive="$cache/$SHELLCHECK_ASSET"
    [[ -f "$archive" ]] ||
      curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$SHELLCHECK_URL"
  else
    archive="$runner_temp/$SHELLCHECK_ASSET"
    curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$SHELLCHECK_URL"
  fi
  echo "$SHELLCHECK_SHA256  $archive" | sha256sum -c -
  if command -v unzip >/dev/null 2>&1; then
    unzip -o -j "$archive" shellcheck.exe -d "$bin" >/dev/null
  else
    local src_path="$archive" dst_path="$bin/shellcheck.exe"
    if command -v cygpath >/dev/null 2>&1; then
      src_path="$(cygpath -w "$archive")"
      dst_path="$(cygpath -w "$dst_path")"
    fi
    python -c 'import shutil, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z, z.open("shellcheck.exe") as src, open(sys.argv[2], "wb") as dst:
    shutil.copyfileobj(src, dst)' "$src_path" "$dst_path"
  fi
  chmod +x "$bin/shellcheck.exe"
  local got
  got=$("$bin/shellcheck.exe" --version)
  got="${got//$'\r'/}"
  if [[ "$got" != *"version: ${SHELLCHECK_VERSION}"* ]]; then
    echo "::error::shellcheck --version did not report version: ${SHELLCHECK_VERSION} (got: $got)" >&2
    exit 1
  fi
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$bin" >>"$github_path"
  else
    echo "$bin" >>"$github_path"
  fi
}

py="$(dirname "$(command -v python)")"
[[ -e "$py/python3.exe" ]] || cp "$py/python.exe" "$py/python3.exe"
reqs="$runner_temp/hook-tools-requirements.txt"
awk -v re="$pkg_regex" '$0 ~ re { p = 1 } p { print } p && !/\\$/ { p = 0 }' .github/requirements-ci.txt >"$reqs"
cat .github/requirements-windows-hook-tools.txt >>"$reqs"
python -m pip install --disable-pip-version-check --only-binary=:all: --require-hashes --requirement "$reqs"
install_shellcheck
GOBIN="$runner_temp/gobin" go install "golang.org/x/tools/cmd/goimports@$goimports_version"
echo "$runner_temp/gobin" >>"$github_path"
