# machine-health setup: apply

**Non-interactive write paths** (named in the argument-hint; each targets a shipped check or
remediation, a custom check, a muted key or a service name the owner gave, so no interview is
needed):

- `disable=<check-id>`. Write `"enabled": false` for that check to the overlay.
- `deprecate=<check-id>`. Write `"deprecated": true` plus a `deprecation_reason` (from a
  `reason=<text>` argument when supplied, else a short default) to the overlay.
- `demote=<check-id>`. Write `"cadence": "monthly"` for that check to the overlay.
- `approve=<remediation-id>`. Approve the remediation in `<StateBase>/state/approvals.json`
  (`Set-ApprovalState -Action approve -RemediationId <id>`). A supplied `approve=` argument is the
  explicit user decision; never approve a remediation not named in the arguments or the interview.
- `revoke=<remediation-id>`. Set the remediation back to not approved
  (`Set-ApprovalState -Action revoke -RemediationId <id>`).
- `review-check=<check-id>`. Record the owner's review of one custom check in
  `<StateBase>/state/approvals.json` (`Set-ApprovalState -Action review-check -CheckId <id>`), so
  the custom-check clamp no longer caps its CRIT at WARN. The id must be a custom check the overlay
  registers. A supplied `review-check=` argument is the owner's decision that they read the check's
  script; never record a review for a check not named in the arguments or the interview, and never
  for "all" or a list.
- `unreview-check=<check-id>`. Withdraw that review, so the clamp holds the check again
  (`Set-ApprovalState -Action unreview-check -CheckId <id>`); a check with no review throws.
- `unmute=<key>`. Remove the muted finding with that FindingKey (`<kind>:<16 hex>`) under every
  check id in `<StateBase>/state/mutes.json` (`Set-ApprovalState -Action unmute -FindingKey <key>`).
- `exclude-service=<name>`. Add the service name to
  `check_overrides.services.service_exclusions` in `<StateBase>/state/approvals.json`, so
  `restart-stopped-service` never starts that service
  (`Set-ApprovalState -Action exclude-service -ServiceName '<name>'`). A name already listed, in any
  case, is skipped (`Changed` false).
- `include-service=<name>`. Remove the service name, in any case, from that list
  (`Set-ApprovalState -Action include-service -ServiceName '<name>'`); a name not listed throws.

A service name goes into the command in single quotes, as above, so `$` and a backtick in it stay
literal. Before running anything, refuse a name holding a single quote (`'` or U+2018 to U+201B,
each of which PowerShell reads as one) or a line break: the first would end the quoted string and
the second the one-line command, so such a name never reaches the command line.

Approvals, check reviews, mutes and service exclusions are written only through `Set-ApprovalState`, under the rule in
`<plugin-root>/skills/audit/reference/shared/approvals.md`, "Writing approvals and mutes".
Run it appended to the [roots block](../SKILL.md#resolving-the-state-root), replacing `<action> <arguments>`
with the action and its arguments from the list above:

```powershell
$lib = Join-Path $pluginRoot 'skills/audit/scripts/windows/lib/Set-ApprovalState.ps1'; . $lib; Set-ApprovalState -StateBase $stateRoot -Action <action> <arguments>
```

A thrown error means nothing was written: report its message as the FAIL, never retry by editing
the file. On success, report the returned `Changed`; no re-read follows. A write can return
`Changed` false when the entry was already in that state, but the removals `unmute=` and
`include-service=` throw when nothing matches, so their success always means the entry is gone.

Reject an argument targeting an unknown check id, remediation or muted key with the same message
`check` would give, rather than writing a dangling entry.

**Interview** (no write arguments and an interactive session), one decision at a time:

1. **Read current state first** and present the `check` summary: checks shipped, checks patched by
   the overlay, approvals granted, proposals awaiting a decision.
2. **Walk pending proposals.** For each `<StateBase>/TODO.md` proposal, present it with a
   recommendation, apply the user's decision to the overlay, and mark the proposal resolved in
   `TODO.md`.
3. **Interview catalog changes** against the merged view: disable (`"enabled": false`), retire
   (`"deprecated": true` + `deprecation_reason`), or demote to monthly (`"cadence": "monthly"`).
4. **Register custom checks** when the user wants one (always interactive, it authors a script):
   write the script to `<StateBase>/scripts/windows/checks/Test-<Thing>.ps1` (single JSON object per
   `<plugin-root>/skills/audit/reference/shared/output-schema.md`, `-Human` mode included), then add a full schema-valid
   overlay entry with `script` set to `scripts/windows/checks/Test-<Thing>.ps1`. Merge and resolution
   semantics: `<plugin-root>/skills/audit/reference/shared/catalog-overlay.md`. A new
   custom check starts clamped (CRIT capped at WARN until 3 clean runs). Offer the owner a review
   of an existing custom check one check at a time: show its script, and on an explicit yes to
   that check write `Set-ApprovalState -Action review-check` (above). Never record a review the
   owner did not give for that check, and never for a check you just authored in this session
   before the owner has read it.
5. **Offer remediation approvals.** The two shipped remediations (`restart-stopped-service`,
   `clear-temp-files`) default to not approved. Present each with its risk posture from
   `<plugin-root>/skills/audit/reference/windows/remediation-policy.md`; on an explicit yes, write the approval through
   `Set-ApprovalState -Action approve` (above). Never enable a remediation the user did not explicitly approve.
6. **Confirm the report directory.** Show where reports land (the `report_dir` plugin option when
   set, else `$env:USERPROFILE\Documents\MachineHealth`). The option is stored in plugin config,
   not the overlay; reconfigure `report_dir` through Claude Code's native flow, interactively with
   `/plugin configure machine-health@<marketplace>` or by a headless route, as the marketplace's
   plugin-reconfiguration convention gives them in
   [§ The routes](../../../reference/plugin-reconfiguration.md#the-routes)
   (it owns the verified-version record). Apply the scope and failure-signal caveats in its
   [§ Caveats every setup skill's short form carries](../../../reference/plugin-reconfiguration.md#caveats-every-setup-skills-short-form-carries).
   Read both sections and print what they give, the fallback route, its behavior on an
   already-installed plugin and the scope to pass included, rather than only naming them, and
   leave out the verified-version record.
   `<marketplace>` is the owner's installed marketplace name: fill it in only when the
   owner gave it in this conversation, else hand the commands over with `<marketplace>` as written.
   Never search, list or read files (manifests, the plugin cache, settings) to find it. Where a
   route takes the value as JSON, write a Windows path with `\\` or forward slashes, since a bare
   `\` is a JSON escape. Never uninstall to reconfigure; that section links what an uninstall
   deletes. This skill never writes user settings or `pluginConfigs`. Afterwards rerun `check` in a
   **fresh session**, since a same-session `check` can still show the old value, and report the
   observed effective value, never an unobserved change.

   - **Pointer**: for the headless command's flags, how it reports a saved or refused value, and
     when a saved value applies, fetch
     [plugin CLI reference § plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
     live.

Re-running `apply` after everything is already set changes nothing and reports "already configured".
