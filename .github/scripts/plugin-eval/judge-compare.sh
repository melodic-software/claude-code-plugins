#!/usr/bin/env bash
set -eo pipefail
: "${AFTER_ONLY:=}" "${BEFORE:=}" "${AFTER:=}" "${BEFORE_MANIFEST:=}" "${AFTER_MANIFEST:=}" "${BASE:=}" "${HEAD_SHA:=}" "${RUN_URL:=}" "${ADVISORY:=}" "${PROBES:=}" "${GITHUB_RUN_ID:=}" "${RUNNER_TEMP:=}" "${GITHUB_OUTPUT:=}" "${GITHUB_STEP_SUMMARY:=}"
sides=(BEFORE AFTER)
arms=(--before "$BEFORE" --after "$AFTER")
if [[ "$AFTER_ONLY" == true ]]; then
  sides=(AFTER)
  arms=(--after "$AFTER" --after-only)
fi
for side in "${sides[@]}"; do
  dir=${!side}
  want_var=${side}_MANIFEST
  sum=$(sha256sum <"$dir/manifest.sha256")
  if [[ "${sum%% *}" != "${!want_var}" ]] || ! (cd "$dir" && sha256sum --quiet -c manifest.sha256); then
    echo "::error::the ${side,,} arm's files do not match the manifest its pass recorded"
    exit 1
  fi
done
extra=()
[[ "$ADVISORY" == true ]] && extra=(--advisory)
[[ "$PROBES" == true ]] && extra+=(--no-record)
status=0
out=$(node .base/.github/scripts/plugin-eval/compare-verdict.mjs "${arms[@]}" --base "$BASE" --head "$HEAD_SHA" \
  --run-id "$GITHUB_RUN_ID" --run-url "$RUN_URL" --out "$RUNNER_TEMP/record.md" "${extra[@]}") || status=$?
printf '%s\n' "$out"
verdict=$(sed -nE 's/^compare-verdict: ([A-Z]+) .*/\1/p' <<<"$out" | tail -n 1)
echo "verdict=${verdict:-UNKNOWN}" >>"$GITHUB_OUTPUT"
if [[ "$AFTER_ONLY" == true && "$verdict" != PASS ]]; then exit 1; fi
cat "$RUNNER_TEMP/record.md" >>"$GITHUB_STEP_SUMMARY" || true
if [[ "$PROBES" == true ]]; then
  for side in BEFORE AFTER; do
    printf '\n#### The %s arm\n\n' "${side,,}"
    awk '/^Result: /{on=0} /^Invocation probe fire rates/{on=1} on' "${!side}/summary.md"
  done >>"$GITHUB_STEP_SUMMARY"
fi
delimiter=$(openssl rand -hex 16)
{
  echo "body<<$delimiter"
  cat "$RUNNER_TEMP/record.md"
  echo "$delimiter"
} >>"$GITHUB_OUTPUT"
exit "$status"
