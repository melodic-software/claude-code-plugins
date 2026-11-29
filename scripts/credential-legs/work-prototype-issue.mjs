const KEY_ONLY = ["Write the key's credit-stop marker", "Scan the key's credit-stop marker for credentials", "Upload the key's credit-stop marker"];
const HEADER = `  build-prototype:
    name: Build Prototype
    needs: check-key-credit
    if: needs.check-key-credit.outputs.next-leg != 'subscription'
`;
const NEXT_OUTPUTS = "      next-leg: ${{ steps.next.outputs.next-leg }}\n      next-reason: ${{ steps.next.outputs.next-reason }}\n";
const CREDENTIAL_CALL = `          credential-set: \${{ secrets.ISSUE_LANE_CLAUDE_API_KEY != '' }}
          key-off: \${{ vars.CLAUDE_API_KEYS_DISABLED == 'true' }}`;
const API_KEY = "          api-key: ${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}\n";
const shared = (leg) => [
  ["          leg: key\n", `          leg: ${leg}\n`, 1],
  ['          fallback-reason: ""', "          fallback-reason: ${{ steps.credential.outputs.fallback-reason }}", 1],
  ["          JOB_ID: build-prototype\n", `          JOB_ID: build-prototype-${leg}\n`, 1],
];

export default {
  workflow: ".github/workflows/work-prototype-issue-build.yml",
  key: "build-prototype",
  legs: [
    {
      job: "build-prototype-subscription",
      drop: KEY_ONLY,
      replace: [
        [
          HEADER,
          `  build-prototype-subscription:
    name: Build Prototype Subscription
    needs: [check-key-credit, build-prototype]
    if: >-
      \${{ !cancelled() && (needs.build-prototype.outputs.next-leg == 'subscription'
      || needs.check-key-credit.outputs.next-leg == 'subscription') }}
`,
          1,
        ],
        [
          NEXT_OUTPUTS,
          `${NEXT_OUTPUTS}      credential-present: \${{ steps.credential.outputs.present }}
`,
          1,
        ],
        ...shared("subscription"),
        [
          CREDENTIAL_CALL,
          `          credential-set: \${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN != '' }}
          fallback-set: \${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != '' }}
          reason: \${{ needs.build-prototype.outputs.next-reason || needs.check-key-credit.outputs.next-reason }}`,
          1,
        ],
        [API_KEY, "          subscription-token: ${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}\n          fallback-ready: ${{ steps.credential.outputs.fallback-ready }}\n", 1],
        [
          `      - name: Report the key's handoff
        if: always() && steps.run.outputs.handoff == 'true'
        continue-on-error: true
        timeout-minutes: 1
        env:
          LANE_CLASS: \${{ steps.run.outputs.lane-class }}
        run: |
          case "$LANE_CLASS" in
            auth) line="the API refused ISSUE_LANE_CLAUDE_API_KEY (class auth); the owner must replace the secret, and build-prototype-subscription runs on the subscription token" ;;
            *) line="ISSUE_LANE_CLAUDE_API_KEY hit a credit stop (class credit-stop); build-prototype-subscription runs on the subscription token" ;;
          esac
          echo "::warning::$line"`,
          `      - name: Report the subscription's handoff
        if: always() && steps.run.outputs.handoff == 'true'
        continue-on-error: true
        timeout-minutes: 1
        env:
          HANDOFF_REASON: \${{ steps.run.outputs.handoff-reason }}
        run: |
          line="ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN handed off (\${HANDOFF_REASON:-unknown}); build-prototype-fallback runs on FALLBACK_CLAUDE_CODE_OAUTH_TOKEN"
          echo "::notice::$line"`,
          1,
        ],
      ],
    },
    {
      job: "build-prototype-fallback",
      drop: [...KEY_ONLY, "Report the key's handoff", "Pick the next leg"],
      replace: [
        [
          HEADER,
          `  build-prototype-fallback:
    name: Build Prototype Fallback
    needs: build-prototype-subscription
    if: >-
      \${{ !cancelled() && (needs.build-prototype-subscription.outputs.next-leg == 'fallback'
      || needs.build-prototype-subscription.outputs.credential-present == 'false') }}
`,
          1,
        ],
        [NEXT_OUTPUTS, "", 1],
        ...shared("fallback"),
        [
          CREDENTIAL_CALL,
          `          credential-set: \${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != '' }}
          reason: \${{ needs.build-prototype-subscription.outputs.next-reason }}`,
          1,
        ],
        [API_KEY, "          fallback-token: ${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}\n", 1],
      ],
    },
  ],
};
