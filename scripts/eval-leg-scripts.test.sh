#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/check-bwrap.sh .github/scripts/plugin-eval/install-root-tools.sh .github/scripts/plugin-eval/choose-plugins.sh .github/scripts/plugin-eval/stage-suites.sh .github/scripts/plugin-eval/copy-plugin.sh .github/scripts/plugin-eval/print-bash-traces.sh .github/scripts/lib/install-pinned-ffmpeg.sh .github/scripts/lib/install-pinned-goimports.sh .github/scripts/lib/install-pinned-shfmt.sh .github/scripts/lib/install-pinned-typos.sh .github/scripts/lib/shared-action-release.bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=test-git-helpers.sh
. "$ROOT/scripts/test-git-helpers.sh"

T="$(mktemp -d)" || exit 2
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/stub" "$T/empty" "$T/rt" "$T/cache" "$T/root"
cat >"$T/stub/curl" <<EOF
#!/bin/sh
touch "$T/curl-ran"
while [ \$# -gt 0 ]; do
  if [ "\$1" = -o ]; then shift; printf x >"\$1"; fi
  shift
done
EOF
chmod +x "$T/stub/curl"
S="$ROOT/.github/scripts"
P="PATH=$PATH"

expect() {
  local name=$1 want_rc=$2 want=$3 envs=()
  shift 3
  while [[ $1 != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  out=$(env -i "${envs[@]}" /bin/bash "$@" 2>&1)
  local rc=$?
  if [[ $rc -eq $want_rc && "$(tail -1 <<<"$out")" == "$want" ]]; then
    ok "$name"
  else
    fail "$name: exit $rc, output [$out]"
  fi
}

expect "a dispatch target outside plugins/ is refused" 1 "::error::target must be a plugin directory, plugins/<name>" \
  "$P" EVENT=workflow_dispatch TARGET=docs GITHUB_OUTPUT="$T/out1" -- "$S/plugin-eval/choose-plugins.sh"
expect "a dispatch target is chosen" 0 "" \
  "$P" EVENT=workflow_dispatch TARGET=plugins/foo/ GITHUB_OUTPUT="$T/out2" -- "$S/plugin-eval/choose-plugins.sh"
if [[ "$(cat "$T/out2")" == $'go=true\nlist<<EOF\nplugins/foo\nEOF' ]]; then
  ok "the chosen target is written as go and list"
else
  fail "choose-plugins wrote [$(cat "$T/out2")]"
fi

mkdir -p "$T/traces/demo"
printf '{"cases":[{"name":"c1","arms":{"with":[{"tracePath":"%s"}]}}]}' "$T/absent.jsonl" >"$T/traces/demo/results.json"
expect "an unknown trace mode is refused" 2 "unknown mode: all" \
  "$P" OUT="$T/traces" -- "$S/plugin-eval/print-bash-traces.sh" all

expect "a plugin with no eval suite is skipped" 0 "::notice::plugins/none has no eval suite; skipped." \
  "$P" LIST=plugins/none ROOT="$T/root" DETERMINISTIC=false GITHUB_OUTPUT="$T/out3" -- "$S/plugin-eval/stage-suites.sh"
if [[ "$(cat "$T/out3")" == go=false ]]; then ok "nothing staged writes go=false"; else fail "stage-suites wrote [$(cat "$T/out3")]"; fi

mkdir -p "$T/src/demo/evals/c1" "$T/copies/demo"
printf 'hi\n' >"$T/src/demo/evals/c1/prompt.md"
printf 'stale\n' >"$T/copies/demo/stale.txt"
expect "a plugin is copied and its copy's path printed" 0 "$T/copies/demo" \
  "$P" PLUGIN_COPY_ROOT="$T/copies" -- "$S/plugin-eval/copy-plugin.sh" "$T/src/demo"
if [[ -f "$T/copies/demo/evals/c1/prompt.md" && ! -e "$T/copies/demo/stale.txt" ]]; then
  ok "the copy replaces an earlier one"
else
  fail "the copy kept stale files or missed the suite"
fi
expect "HOME/.ep is the default copy root" 0 "$T/home/.ep/demo" \
  "$P" HOME="$T/home" -- "$S/plugin-eval/copy-plugin.sh" "$T/src/demo"
expect "a relative copy root is refused" 1 "::error::PLUGIN_COPY_ROOT must be an absolute path" \
  "$P" PLUGIN_COPY_ROOT=copies -- "$S/plugin-eval/copy-plugin.sh" "$T/src/demo"
expect "a copy root inside a repository is refused" 1 "::error::$ROOT/.ep sits inside the repository at $ROOT" \
  "$P" PLUGIN_COPY_ROOT="$ROOT/.ep" -- "$S/plugin-eval/copy-plugin.sh" "$T/src/demo"
expect "a missing plugin directory is refused" 1 "::error::$T/src/none is not a directory" \
  "$P" PLUGIN_COPY_ROOT="$T/copies" -- "$S/plugin-eval/copy-plugin.sh" "$T/src/none"

mkdir -p "$T/repo/plugins/demo/evals"
git_init_safe "$T/repo"
expect "a plugin in a checkout is copied" 0 "$T/copies/demo" \
  "$P" PLUGIN_COPY_ROOT="$T/copies" -- "$S/plugin-eval/copy-plugin.sh" "$T/repo/plugins/demo"
repo="$(cd "$T/repo" && pwd -P)"
if [[ "$(cat "$T/copies/demo.checkout" 2>&1)" == "$repo" ]]; then
  ok "the copy's .checkout names the checkout it came from"
else
  fail "demo.checkout holds [$(cat "$T/copies/demo.checkout" 2>&1)], not $repo"
fi
mkdir -p "$T/repo/plugins/evals"
expect "a plugin directory named evals is copied under another name" 0 "$T/copies/evals-plugin" \
  "$P" PLUGIN_COPY_ROOT="$T/copies" -- "$S/plugin-eval/copy-plugin.sh" "$T/repo/plugins/evals/"
if [[ "$(cat "$T/copies/evals-plugin.checkout" 2>&1)" == "$repo" ]]; then
  ok "a renamed copy's .checkout names the checkout it came from"
else
  fail "evals-plugin.checkout holds [$(cat "$T/copies/evals-plugin.checkout" 2>&1)], not $repo"
fi
expect "a plugin outside any checkout is copied" 0 "$T/copies/demo" \
  "$P" PLUGIN_COPY_ROOT="$T/copies" -- "$S/plugin-eval/copy-plugin.sh" "$T/src/demo"
if [[ ! -e "$T/copies/demo.checkout" ]]; then
  ok "a copy from outside any checkout leaves no .checkout behind"
else
  fail "demo.checkout outlived a copy from outside any checkout"
fi

expect "a missing bwrap is refused" 1 "::error::bwrap is not on PATH: the Bash sandbox needs it" \
  PATH="$T/empty" -- "$S/plugin-eval/check-bwrap.sh"

asset=ffmpeg-n8.1.3-9-g29e619e767-linux64-gpl-8.1.tar.xz
expect "a downloaded X64 ffmpeg archive with the wrong SHA-256 is refused" 1 "::error::$asset does not match FFMPEG_SHA256" \
  PATH="$T/stub:$PATH" RUNNER_ARCH=X64 RUNNER_TEMP="$T/rt" GITHUB_PATH="$T/path" -- "$S/lib/install-pinned-ffmpeg.sh" "$T/bin"
printf x >"$T/cache/$asset"
rm -f "$T/curl-ran"
expect "a cached X64 ffmpeg archive is checked too" 1 "::error::$asset does not match FFMPEG_SHA256" \
  PATH="$T/stub:$PATH" RUNNER_ARCH=X64 GITHUB_PATH="$T/path" -- "$S/lib/install-pinned-ffmpeg.sh" "$T/bin" "$T/cache"
if [[ ! -e "$T/curl-ran" ]]; then ok "a cached archive is not downloaded again"; else fail "curl ran with the archive cached"; fi
asset_arm=ffmpeg-n8.1.3-9-g29e619e767-linuxarm64-gpl-8.1.tar.xz
expect "a downloaded ARM64 ffmpeg archive with the wrong SHA-256 is refused" 1 "::error::$asset_arm does not match FFMPEG_SHA256" \
  PATH="$T/stub:$PATH" RUNNER_ARCH=ARM64 RUNNER_TEMP="$T/rt" GITHUB_PATH="$T/path" -- "$S/lib/install-pinned-ffmpeg.sh" "$T/bin"
out=$(env -i "$P" /bin/bash "$S/lib/install-pinned-ffmpeg.sh" 2>&1)
rc=$?
if [[ $rc -eq 1 && $out == *"usage: install-pinned-ffmpeg.sh <bin-dir> [cache-dir]" ]]; then
  ok "no bin dir is a usage error"
else
  fail "no bin dir: exit $rc, output [$out]"
fi

go_version=$(sed -n 's/^GO_VERSION=//p' "$S/lib/install-pinned-goimports.sh")
asset="go$go_version.linux-amd64.tar.gz"
asset_arm="go$go_version.linux-arm64.tar.gz"
goimports_envs=(PATH="$T/stub:$PATH" RUNNER_TEMP="$T/rt" GITHUB_PATH="$T/path")
expect "a downloaded X64 Go archive with the wrong SHA-256 is refused" 1 "::error::$asset does not match GO_SHA256" \
  "${goimports_envs[@]}" RUNNER_ARCH=X64 -- "$S/lib/install-pinned-goimports.sh" "$T/bin"
mkdir -p "$T/goimports-cache"
printf x >"$T/goimports-cache/$asset"
rm -f "$T/curl-ran"
expect "a cached X64 Go archive is checked too" 1 "::error::$asset does not match GO_SHA256" \
  "${goimports_envs[@]}" RUNNER_ARCH=X64 -- "$S/lib/install-pinned-goimports.sh" "$T/bin" "$T/goimports-cache"
if [[ ! -e "$T/curl-ran" ]]; then ok "a cached Go archive is not downloaded again"; else fail "curl ran with the Go archive cached"; fi
expect "a downloaded ARM64 Go archive with the wrong SHA-256 is refused" 1 "::error::$asset_arm does not match GO_SHA256" \
  "${goimports_envs[@]}" RUNNER_ARCH=ARM64 -- "$S/lib/install-pinned-goimports.sh" "$T/bin"
out=$(env -i "$P" /bin/bash "$S/lib/install-pinned-goimports.sh" 2>&1)
rc=$?
if [[ $rc -eq 1 && $out == *"usage: install-pinned-goimports.sh <bin-dir> [cache-dir]" ]]; then
  ok "no goimports bin dir is a usage error"
else
  fail "no goimports bin dir: exit $rc, output [$out]"
fi

actions="$T/ci workflows/.github/actions"
mkdir -p "$actions/setup-api-budget" "$actions/_shared"
cat >"$actions/_shared/install-release.sh" <<'EOF'
#!/usr/bin/env bash
mkdir -p "$RUNNER_TEMP/ci-workflows/bin"
printf '%s\n' "$URL" "$SHA256" "$URL_ARM64" "$SHA256_ARM64" "member=$ARCHIVE_MEMBER" >"$RUNNER_TEMP/ci-workflows/bin/$BIN"
echo "$RUNNER_TEMP/ci-workflows/bin" >>"$GITHUB_PATH"
EOF
sha_x64=$(printf 'a%.0s' {1..64})
sha_arm64=$(printf 'b%.0s' {1..64})

write_shared_action() {
  local tool=$1 version=$2
  mkdir -p "$actions/$tool"
  cat >"$actions/$tool/action.yml" <<EOF
inputs:
  version:
    default: $version
  sha256:
    default: $sha_x64
  windows-sha256:
    default: $sha_arm64
runs:
  steps:
    - env:
        SHA256_ARM64: $sha_arm64
    - env:
        SHA256_ARM64: $sha_arm64
EOF
}

check_shared_installer() {
  local tool=$1 x64_url=$2 arm64_url=$3 member=$4 want
  local script="$S/lib/install-pinned-$tool.sh"
  local envs=("$P" RUNNER_TEMP="$T/rt" GITHUB_PATH="$T/$tool-path" API_BUDGET_SCRIPT="$actions/setup-api-budget/api-budget.bash")
  write_shared_action "$tool" 9.8.7
  expect "$tool installs from the pins of the ci-workflows action" 0 "" "${envs[@]}" -- "$script" "$T/tools/bin"
  want=$(printf '%s\n' "$x64_url" "$sha_x64" "$arm64_url" "$sha_arm64" "member=$member")
  if [[ -x "$T/tools/bin/$tool" && "$(cat "$T/tools/bin/$tool")" == "$want" ]]; then
    ok "$tool gets the release, both checksums and the archive member"
  else
    fail "$tool was installed from [$(cat "$T/tools/bin/$tool" 2>&1)]"
  fi
  if [[ ! -e "$T/$tool-path" ]]; then ok "$tool adds no folder of the runner to PATH"; else fail "$tool wrote [$(cat "$T/$tool-path")] to GITHUB_PATH"; fi
  write_shared_action "$tool" moved
  expect "$tool stops when the action no longer holds a version" 1 "::error::$actions/setup-api-budget/../$tool/action.yml holds no version in the form shared-action-release.bash reads. Fix: read the value from where ci-workflows now pins it. Not a fix: a second pin here." \
    "${envs[@]}" -- "$script" "$T/tools/bin"
}
check_shared_installer shfmt https://github.com/mvdan/sh/releases/download/v9.8.7/shfmt_v9.8.7_linux_amd64 \
  https://github.com/mvdan/sh/releases/download/v9.8.7/shfmt_v9.8.7_linux_arm64 ''
check_shared_installer typos https://github.com/crate-ci/typos/releases/download/v9.8.7/typos-v9.8.7-x86_64-unknown-linux-musl.tar.gz \
  https://github.com/crate-ci/typos/releases/download/v9.8.7/typos-v9.8.7-aarch64-unknown-linux-musl.tar.gz ./typos

mkdir -p "$T/leg/.base" "$T/npm" "$T/tools"
touch "$T/leg/.base/package.json" "$T/leg/.base/package-lock.json"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "npm $*"\n[ "$1" != audit ] || exit "$AUDIT_RC"\n' >"$T/npm/npm"
chmod +x "$T/npm/npm"
cd "$T/leg" || exit 1
expect "install-root-tools checks the signatures of the locked tools" 0 "npm audit signatures --prefix $T/tools" \
  PATH="$T/npm:$PATH" AUDIT_RC=0 GITHUB_PATH="$T/leg/path" -- "$S/plugin-eval/install-root-tools.sh" "$T/tools"
rm "$T/leg/path"
expect "install-root-tools stops when a signature does not verify" 1 "npm audit signatures --prefix $T/tools" \
  PATH="$T/npm:$PATH" AUDIT_RC=1 GITHUB_PATH="$T/leg/path" -- "$S/plugin-eval/install-root-tools.sh" "$T/tools"
if [[ ! -e "$T/leg/path" ]]; then ok "a failed audit adds nothing to PATH"; else fail "a failed audit adds nothing to PATH"; fi
cd "$ROOT" || exit 1

test_harness::report
