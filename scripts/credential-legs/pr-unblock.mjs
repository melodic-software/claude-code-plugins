import { readRunnerCalls } from "./read-runner-calls.mjs";

const call = (workflow, key, select, comments, gate = "") =>
  readRunnerCalls({
    workflow: `.github/workflows/${workflow}`,
    key,
    role: "PR_UNBLOCK",
    upstream: [select],
    comments,
    subscription: {
      if: `>-
      \${{ !cancelled() && needs.${select}.outputs.proceed == 'true'
${gate}      && needs.${key}-handoff.outputs.posted != 'true' }}`,
    },
  });

const RUNG_UP_GATE = "      && needs.fix-ci-rung-up.result != 'skipped'\n";

const calls = (file) => [
  [file("resolve-conflicts"), "resolve-conflicts", "resolve-conflicts-select"],
  [file("address-feedback"), "address-feedback", "address-feedback-select"],
  [file("review-dependency"), "review-dependency", "review-dependency-select"],
  [file("fix-ci"), "fix-ci", "fix-ci-context"],
  [file("fix-ci"), "fix-ci-rung-up", "fix-ci-context", RUNG_UP_GATE],
];

export default [
  ...calls(() => "pr-unblock.yml"),
  ...calls((activity) => `pr-unblock-${activity}.yml`),
].map(([workflow, key, select, gate]) => call(workflow, key, select, 0, gate));
