#!/usr/bin/env bash
set -euo pipefail

tree="${1:?usage: add-plugin-bundles.sh FOLDER}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
assembled="$root/.dist/dead-suppressions"
trap 'rm -rf -- "$assembled"' EXIT

bash "$root/scripts/assemble-plugins.sh" --all --out-dir "${assembled#"$root/"}"
cp -R -- "$assembled/plugins" "$tree/"
