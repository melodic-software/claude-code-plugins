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

py="$(dirname "$(command -v python)")"
[[ -e "$py/python3.exe" ]] || cp "$py/python.exe" "$py/python3.exe"
reqs="$runner_temp/hook-tools-requirements.txt"
awk -v re="$pkg_regex" '$0 ~ re { p = 1 } p { print } p && !/\\$/ { p = 0 }' .github/requirements-ci.txt >"$reqs"
cat .github/requirements-windows-hook-tools.txt >>"$reqs"
python -m pip install --disable-pip-version-check --only-binary=:all: --require-hashes --requirement "$reqs"
GOBIN="$runner_temp/gobin" go install "golang.org/x/tools/cmd/goimports@$goimports_version"
echo "$runner_temp/gobin" >>"$github_path"
