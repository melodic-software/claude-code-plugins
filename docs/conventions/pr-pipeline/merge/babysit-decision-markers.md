# The local babysit lane: decision markers

While that review may still come (the head's newest PR Require Checks run has not completed, or a pr-review-main run whose `run-name`, `PR Review Main #<pr> <head>`, names this pull request and head has not), the lanes are unbound as `main-review-pending` and the security lane holds no CRITICAL count, so the merge waits for the review instead of escalating on an earlier head's count; once the run completes without binding, the rules above apply again. Each lane runs one leg on the reviews role's credentials in the review lanes' order: the API key (`REVIEWS_CLAUDE_API_KEY`); then, for a lane whose key leg handed off (a credit stop, a 401 or 402) or whose key is empty, the subscription token (`REVIEWS_CLAUDE_CODE_OAUTH_TOKEN`) in the `review-subscription` job; then, for a lane that leg handed off (a limit stop, a credit stop, a 401 or 402, or an empty token) with `FALLBACK_CLAUDE_CODE_OAUTH_TOKEN` set, the fallback token in `review-fallback`. Each leg is a job on a new VM holding one credential, and a route job with no secret passes on only lanes whose handoff reason is in a closed set. The key leg checks out the main tip when it starts and records that commit; a later leg checks out the recorded commit, which the route passes on only as 40 hex characters, so a re-run of an old run cannot bring back older review code. Every leg writes the same verdict, so neither the report-review-counts job nor the gate depends on the leg; the lane record (`report-lane-outcome`) names the credential and why the leg ran. A handed-off leg stays green, so a later leg's verdict still comes from a successful run. A run whose first attempt failed before any lane's verdict write started (every leg stopped) is re-run once, recorded, by the lost-run reconciler, as a lost pr-verify run is (`maintenance-reconcile-lost-runs`); any other run that leaves no verdict leaves the lanes unbound until the next push.

  `merge.diff-check.denied-paths` (empty here) joins the person classes.
  `test_merge_holds_sync.py` derives the JS and Python import closures and requires them on the
  floor, with every pr-merge script as `gate`. No other path
  is held for being trusted (owner direction 2026-10-24): the trusted-actor list and every other
  path merge on the review lanes, which judge them. A
  `plugins/<plugin>/.claude-plugin/plugin.json` or `.claude-plugin/marketplace.json` change that
  installs or runs something new is a security-review finding, not a hold; where
  `high-path-floor` is on, the gate still scores it HIGH as `manifest-review-required`, and this
  repository sets it off. Here the security review is the only control on such a change: no
  deterministic check holds it, and the review's CRITICAL rating of an added `hooks`,
  `mcpServers`, `lspServers` or `monitors` key, or a marketplace entry added, removed or
  repointed, is what holds it ([owner decision Q-FLOOR (B)](https://github.com/melodic-software/claude-code-plugins/pull/9826#issuecomment-6399729716)).

- **Trusted-actor widening.** A change that adds or widens an entry in
  `.github/standards/trusted-actors/trusted-actors.json` scores HIGH as
  `trust-gate:trusted-actors` in both lanes and waits for the owner, whatever `high-path-floor`
  says and whatever an adopted author's own paths leave off the floor. The gate compares the
  base and head entries: a change that only removes entries merges; an added or changed entry,
  any other key changed, a side that cannot be read or parsed or repeats a key, and an added,
  removed, renamed or copied list hold. An owner cost decision does not clear it.

- **Security findings.** The security lane flags; only a CRITICAL finding, its top tier, holds the
  merge, as `security-finding`. Its inline comments and summary carry the severity lines
  `/review:security-review` defines, and a finding whose severity the gate cannot read counts as
  CRITICAL. Its other open findings are reported as `findings:claude-security-review`.
