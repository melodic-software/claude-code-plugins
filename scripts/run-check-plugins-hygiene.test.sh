#!/usr/bin/env bash
# test-scope: scripts/run-check-plugins-hygiene.sh scripts/lib/hygiene-runner.sh scripts/lib/merge-group-diff.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-check-plugins-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 14 ]]; then
  ok "--list-gates prints all 14 consolidated check-plugins hygiene gates"
else
  bad "--list-gates prints all 14 consolidated check-plugins hygiene gates" "got count=$count"
fi

if grep -qx 'hook-exec-form' <<<"$gates" && grep -qx 'changelog-parity-bump' <<<"$gates" && grep -qx 'vendor-version-bump' <<<"$gates"; then
  ok "--list-gates includes expected plugin and changelog gates"
else
  bad "--list-gates includes expected plugin and changelog gates" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  DIFF_BASE="" GITHUB_EVENT_NAME=workflow_dispatch \
  CHECK_PLUGINS_HYGIENE_ONLY="cant-fail-scan" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/cant-fail-scan.log" ]]; then
  ok "running a single passing gate succeeds and captures its log"
else
  bad "running a single passing gate succeeds and captures its log" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  GITHUB_EVENT_NAME=merge_group QUEUED_PR=failure \
  CHECK_PLUGINS_HYGIENE_ONLY="changelog-parity-bump" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"queued pull request could not be resolved"* ]]; then
  ok "merge_group bump gate fails closed when queued-pr failed"
else
  bad "merge_group bump gate fails closed when queued-pr failed" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

mg_repo="$TMP_ROOT/mg-plugins-repo"
mkdir -p "$mg_repo/scripts/lib" "$mg_repo/docs" "$mg_repo/plugins/alpha/hooks" "$mg_repo/plugins/alpha/.claude-plugin"
cp "$ROOT/scripts/run-check-plugins-hygiene.sh" "$mg_repo/scripts/"
cp "$ROOT/scripts/lib/hygiene-runner.sh" "$mg_repo/scripts/lib/"
cp "$ROOT/scripts/aggregate-hygiene-results.sh" "$mg_repo/scripts/"
if [[ -f "$ROOT/scripts/lib/merge-group-diff.sh" ]]; then
  cp "$ROOT/scripts/lib/merge-group-diff.sh" "$mg_repo/scripts/lib/"
fi
for stub in check-hook-exec-form.sh check-summary-reader-parity.test.sh check-changelog-parity.sh; do
  cat >"$mg_repo/scripts/$stub" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "$stub" "\$*" >>"\${GATE_LOG:?}"
EOF
  chmod +x "$mg_repo/scripts/$stub"
done
printf 'base\n' >"$mg_repo/docs/guide.md"
printf '{}\n' >"$mg_repo/plugins/alpha/hooks/hooks.json"
printf '{"name":"alpha"}\n' >"$mg_repo/plugins/alpha/.claude-plugin/plugin.json"
git -C "$mg_repo" init -q -b main
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "base"
mg_base="$(git -C "$mg_repo" rev-parse HEAD)"

printf 'doc update\n' >"$mg_repo/docs/guide.md"
git -C "$mg_repo" add docs/guide.md
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "unrelated doc"

mg_log="$TMP_ROOT/mg-plugins-fast.log"
: >"$mg_log"
out="$(GATE_LOG="$mg_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-plugins-out1" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-plugins-sum1.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  CHECK_PLUGINS_HYGIENE_ONLY="hook-exec-form summary-reader-parity changelog-parity" \
  bash "$mg_repo/scripts/run-check-plugins-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && ! -s "$mg_log" ]]; then
  ok "merge_group skips unrelated plugin hygiene gates when no plugin/hook/changelog/validator files changed"
else
  bad "merge_group skips unrelated plugin hygiene gates when no plugin/hook/changelog/validator files changed" "rc=$rc log=$(cat "$mg_log") out=$out"
fi

printf '{"hooks":[]}\n' >"$mg_repo/plugins/alpha/hooks/hooks.json"
printf '\n# checker changed\n' >>"$mg_repo/scripts/check-summary-reader-parity.test.sh"
printf '{"name":"alpha","version":"1.0.1"}\n' >"$mg_repo/plugins/alpha/.claude-plugin/plugin.json"
git -C "$mg_repo" add -A
git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "hooks manifest and checker"

fb_log="$TMP_ROOT/mg-plugins-fb.log"
: >"$fb_log"
out="$(GATE_LOG="$fb_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-plugins-out2" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-plugins-sum2.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$mg_base" \
  CHECK_PLUGINS_HYGIENE_ONLY="hook-exec-form summary-reader-parity changelog-parity" \
  bash "$mg_repo/scripts/run-check-plugins-hygiene.sh" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -q '^check-hook-exec-form.sh' "$fb_log" &&
  grep -q '^check-summary-reader-parity.test.sh' "$fb_log" &&
  grep -q '^check-changelog-parity.sh --check' "$fb_log"; then
  ok "merge_group runs plugin hygiene gates when hook, manifest, or validator files change"
else
  bad "merge_group runs plugin hygiene gates when hook, manifest, or validator files change" "rc=$rc log=$(cat "$fb_log") out=$out"
fi

for doc_area in contracts conventions; do
  area_base="$(git -C "$mg_repo" rev-parse HEAD)"
  mkdir -p "$mg_repo/docs/$doc_area/sample"
  printf '# Changelog\n' >"$mg_repo/docs/$doc_area/sample/CHANGELOG.md"
  git -C "$mg_repo" add "docs/$doc_area/sample/CHANGELOG.md"
  git -C "$mg_repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m "touch $doc_area changelog"
  area_log="$TMP_ROOT/mg-plugins-$doc_area.log"
  : >"$area_log"
  out="$(GATE_LOG="$area_log" HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$TMP_ROOT/mg-plugins-out-$doc_area" \
    GITHUB_STEP_SUMMARY="$TMP_ROOT/mg-plugins-sum-$doc_area.md" GITHUB_EVENT_NAME=merge_group DIFF_BASE="$area_base" \
    CHECK_PLUGINS_HYGIENE_ONLY="changelog-parity-order" \
    bash "$mg_repo/scripts/run-check-plugins-hygiene.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -eq 0 ]] && grep -qxF 'check-changelog-parity.sh --check-order' "$area_log"; then
    ok "merge_group runs changelog-parity-order when docs/$doc_area/*/CHANGELOG.md changes"
  else
    bad "merge_group runs changelog-parity-order when docs/$doc_area/*/CHANGELOG.md changes" "rc=$rc log=$(cat "$area_log") out=$out"
  fi
done

test_harness::report
