#!/usr/bin/env bash
set -uo pipefail
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$HOOK_DIR/cloud-shfmt.sh"
# shellcheck source=../lib/real-tool.sh
source "$HOOK_DIR/../lib/real-tool.sh"
PASS=0 FAIL=0
ok() {
  PASS=$((PASS + 1))
  echo "ok: $*"
}
bad() {
  FAIL=$((FAIL + 1))
  echo "FAIL: $*" >&2
}
T=$(mktemp -d)
trap 'rm -rf "${T:?}"' EXIT

BIN="$T/bin"
mkdir -p "$BIN"
for t in bash mktemp rm sha256sum install mkdir uname env cat; do
  ln -s "$(real_tool::path "$t")" "$BIN/$t"
done
cat >"$BIN/curl" <<'EOF'
#!/usr/bin/env bash
[[ -n "${FAKE_RC:-}" ]] && exit "$FAKE_RC"
while (($#)); do [[ "$1" == -o ]] && out=$2; shift; done
printf '%s' "${FAKE_BODY:-}" >"$out"
EOF
chmod +x "$BIN/curl"
NOTE_REL=.local/state/claude-guardrails/shfmt-install-failed

run_step() {
  local home=$1
  shift
  env -i PATH="$BIN" HOME="$home" "$@" "$BIN/bash" "$SUT" >/dev/null 2>&1
  RC=$?
}

H="$T/local"
mkdir -p "$H"
run_step "$H" FAKE_BODY=x
if ((RC == 0)) && [[ ! -e "$H/.local" ]]; then ok "a local session is left alone"; else bad "local session: rc=$RC, $(ls -A "$H")"; fi

H="$T/cloud-fail"
mkdir -p "$H"
run_step "$H" CLAUDE_CODE_REMOTE=true FAKE_RC=6
if ((RC == 0)) && [[ ! -e "$H/.local/bin/shfmt" ]] && grep -q 'download failed: curl exit 6' "$H/$NOTE_REL" 2>/dev/null; then
  ok "a failed download exits 0 and records why"
else
  bad "failed download: rc=$RC, note [$(cat "$H/$NOTE_REL" 2>/dev/null)]"
fi

H="$T/cloud-mismatch"
mkdir -p "$H"
run_step "$H" CLAUDE_CODE_REMOTE=true FAKE_BODY='not shfmt'
if ((RC == 0)) && [[ ! -e "$H/.local/bin/shfmt" ]] && grep -q 'checksum mismatch' "$H/$NOTE_REL" 2>/dev/null; then
  ok "a download with the wrong hash is not installed"
else
  bad "hash mismatch: rc=$RC, note [$(cat "$H/$NOTE_REL" 2>/dev/null)]"
fi

H="$T/cloud-ok"
mkdir -p "$H"
body='#!/bin/sh
echo stub'
sha=$(printf '%s' "$body" | sha256sum)
sha=${sha%% *}
# shellcheck disable=SC2016  # the child shell expands these
if out=$(env -i PATH="$BIN" HOME="$H" FAKE_BODY="$body" "$BIN/bash" -c 'source "$1"; cloud_shfmt::install https://x/y "$2" "$HOME/.local/bin/shfmt"' -- "$SUT" "$sha") &&
  [[ -x "$H/.local/bin/shfmt" && "$("$H/.local/bin/shfmt")" == stub ]]; then
  ok "a download with the matching hash is installed executable"
else
  bad "matching hash: [$out]"
fi

mkdir -p "$H/.local/state/claude-guardrails"
echo stale >"$H/$NOTE_REL"
run_step "$H" CLAUDE_CODE_REMOTE=true FAKE_RC=6
if ((RC == 0)) && [[ ! -e "$H/$NOTE_REL" ]]; then ok "an installed shfmt clears a stale note"; else bad "installed shfmt: rc=$RC, note still there"; fi

pin=$(sed -n 's/^CLOUD_SHFMT_PIN="\(.*\)"$/\1/p' "$SUT")
sha=$(sed -n 's/^CLOUD_SHFMT_SHA="\(.*\)"$/\1/p' "$SUT")
if command -v shfmt >/dev/null 2>&1; then
  shfmt_path=$(command -v shfmt)
  installed_ver=$(shfmt --version 2>/dev/null | head -n1 | tr -d '[:space:]')
  pin_num=${pin#v}
  inst_num=${installed_ver#v}
  if [[ "${CI:-}" == "true" ]]; then
    if [[ "$inst_num" == "$pin_num" ]]; then
      ok "CLOUD_SHFMT_PIN ($pin) matches CI shfmt --version ($installed_ver)"
    else
      bad "CLOUD_SHFMT_PIN ($pin) differs from CI shfmt --version ($installed_ver)"
    fi
    if [[ "$(uname -s)" == "Linux" && "$(uname -m)" == "x86_64" ]]; then
      actual_sha=$(sha256sum "$shfmt_path" 2>/dev/null | awk '{print $1}')
      if [[ "$actual_sha" == "$sha" ]]; then
        ok "CLOUD_SHFMT_SHA matches CI linux/amd64 shfmt binary"
      else
        bad "CLOUD_SHFMT_SHA ($sha) differs from CI shfmt binary ($actual_sha)"
      fi
    fi
  elif [[ "$inst_num" == 3.14.* ]]; then
    ok "installed local shfmt ($installed_ver) is within the supported 3.14.x range for $pin"
  else
    bad "installed local shfmt ($installed_ver) is outside the supported 3.14.x range for $pin"
  fi
else
  if [[ "${CI:-}" == "true" && "$(uname -s)" == "Linux" ]]; then
    bad "shfmt not found on PATH in Linux CI; cannot verify CLOUD_SHFMT_PIN ($pin)"
  else
    echo "SKIP: shfmt not found; pin parity not checked"
  fi
fi

echo "PASS=$PASS FAIL=$FAIL"
((FAIL == 0))
