const HEADER = /^[\s\S]*?\n(?= {4}cache-mode: )/g;
const IF =
  "    if: >-\n      ${{ !cancelled() && needs.select-release.outputs.proceed == 'true' && github.run_attempt == '1'\n";

const subscription = (key, name, extra) => ({
  job: `${key}-subscription`,
  replace: [
    [
      HEADER,
      `  ${key}-subscription:
    name: ${name} Subscription
    needs: [select-release, ${key}]
${IF}      && (needs.${key}.outputs.next-leg == 'subscription' || needs.select-release.outputs.next-leg == 'subscription') }}
`,
      1,
    ],
    ["      leg: key\n", "      leg: subscription\n", 1],
    [`      caller-job-id: ${key}\n`, `      caller-job-id: ${key}-subscription\n`, 1],
    ...extra,
    [
      "      credential: ${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}",
      "      credential: ${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}\n      fallback-credential: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}",
      1,
    ],
  ],
});

const fallback = (key, name, extra) => ({
  job: `${key}-fallback`,
  replace: [
    [
      HEADER,
      `  ${key}-fallback:
    name: ${name} Fallback
    needs: [select-release, ${key}-subscription]
${IF}      && needs.${key}-subscription.outputs.next-leg == 'fallback' }}
`,
      1,
    ],
    ["      leg: key\n", "      leg: fallback\n", 1],
    [`      caller-job-id: ${key}\n`, `      caller-job-id: ${key}-fallback\n`, 1],
    ...extra,
    [
      "      credential: ${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}",
      "      credential: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}",
      1,
    ],
  ],
});

const applyChangelog = {
  workflow: ".github/workflows/upstream-apply-changelog.yml",
  key: "apply-changelog",
  legs: [
    subscription("apply-changelog", "Apply Changelog", [
      [
        "      credit-marker: ${{ needs.select-release.outputs.credit-marker }}\n",
        "      prev-reason: ${{ needs.apply-changelog.outputs.next-reason || needs.select-release.outputs.next-reason }}\n",
        1,
      ],
    ]),
    fallback("apply-changelog", "Apply Changelog", [
      [
        "      credit-marker: ${{ needs.select-release.outputs.credit-marker }}\n",
        "      prev-reason: ${{ needs.apply-changelog-subscription.outputs.next-reason }}\n",
        1,
      ],
    ]),
  ],
};

const verifyEnvScrub = {
  workflow: ".github/workflows/upstream-apply-changelog.yml",
  key: "verify-env-scrub",
  legs: [
    subscription("verify-env-scrub", "Verify Env Scrub", [
      [
        "      key-name: ISSUE_LANE_CLAUDE_API_KEY\n",
        "      key-name: ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN\n      prev-reason: ${{ needs.verify-env-scrub.outputs.next-reason || needs.select-release.outputs.next-reason }}\n",
        1,
      ],
    ]),
    fallback("verify-env-scrub", "Verify Env Scrub", [
      [
        "      key-name: ISSUE_LANE_CLAUDE_API_KEY\n",
        "      key-name: FALLBACK_CLAUDE_CODE_OAUTH_TOKEN\n      prev-reason: ${{ needs.verify-env-scrub-subscription.outputs.next-reason }}\n",
        1,
      ],
    ]),
  ],
};

export default [applyChangelog, verifyEnvScrub];
