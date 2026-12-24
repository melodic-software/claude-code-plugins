const HEADER = /^[\s\S]*?\n(?= {4}cache-mode: )/g;
const IF =
  "    if: >-\n      ${{ !cancelled() && needs.select-release.outputs.proceed == 'true' && github.run_attempt == '1'\n";

const leg = (key, name, suffix, { needs, gate, credential, extra }) => {
  const id = suffix.toLowerCase();
  return {
    job: `${key}-${id}`,
    replace: [
      [
        HEADER,
        `  ${key}-${id}:\n    name: ${name} ${suffix}\n    needs: [select-release, ${needs}]\n${IF}      && ${gate} }}\n`,
        1,
      ],
      ["      leg: key\n", `      leg: ${id}\n`, 1],
      [`      caller-job-id: ${key}\n`, `      caller-job-id: ${key}-${id}\n`, 1],
      extra,
      ["      AGENT_CREDENTIAL: ${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}", credential, 1],
    ],
  };
};

const subscription = (key, name, extra) =>
  leg(key, name, "Subscription", {
    needs: key,
    gate: `(needs.${key}.outputs.next-leg == 'subscription' || needs.select-release.outputs.next-leg == 'subscription')`,
    credential:
      "      AGENT_CREDENTIAL: ${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}\n      FALLBACK_CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}",
    extra,
  });

const fallback = (key, name, extra) =>
  leg(key, name, "Fallback", {
    needs: `${key}-subscription`,
    gate: `needs.${key}-subscription.outputs.next-leg == 'fallback'`,
    credential: "      AGENT_CREDENTIAL: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}",
    extra,
  });

const applyChangelog = {
  workflow: ".github/workflows/upstream-apply-changelog.yml",
  key: "apply-changelog",
  legs: [
    subscription("apply-changelog", "Apply Changelog", [
      "      credit-marker: ${{ needs.select-release.outputs.credit-marker }}\n",
      "      prev-reason: ${{ needs.apply-changelog.outputs.next-reason || needs.select-release.outputs.next-reason }}\n",
      1,
    ]),
    fallback("apply-changelog", "Apply Changelog", [
      "      credit-marker: ${{ needs.select-release.outputs.credit-marker }}\n",
      "      prev-reason: ${{ needs.apply-changelog-subscription.outputs.next-reason }}\n",
      1,
    ]),
  ],
};

const verifyEnvScrub = {
  workflow: ".github/workflows/on-claude-code-release.yml",
  key: "verify-env-scrub",
  legs: [
    subscription("verify-env-scrub", "Verify Env Scrub", [
      "      key-name: ISSUE_LANE_CLAUDE_API_KEY\n",
      "      key-name: ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN\n      prev-reason: ${{ needs.verify-env-scrub.outputs.next-reason || needs.select-release.outputs.next-reason }}\n",
      1,
    ]),
    fallback("verify-env-scrub", "Verify Env Scrub", [
      "      key-name: ISSUE_LANE_CLAUDE_API_KEY\n",
      "      key-name: FALLBACK_CLAUDE_CODE_OAUTH_TOKEN\n      prev-reason: ${{ needs.verify-env-scrub-subscription.outputs.next-reason }}\n",
      1,
    ]),
  ],
};

export default [applyChangelog, verifyEnvScrub];
