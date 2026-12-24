# Permission modes

No lane uses bypass mode or `--dangerously-skip-permissions`, and no hook returns `ask` in a lane
([Classifying a hook](../../../docs/plugin-philosophy.md#classifying-a-hook)). This subsection holds which mode each
lane runs in.

- **Local lanes** launch with `--permission-mode auto`. When the auto-mode classifier denies a
  lane's action, the denial comes back to the session as an error tool result and the session
  moves on; it shows in the transcript and in `claude logs <id>`. Whether it reaches lane
  telemetry is unprobed.
- **CI lanes** run with no prompt handler, so an unlisted tool is denied. Intake triage and the
  review lanes pass `--permission-mode dontAsk` with a fixed tool allowlist. Read-runner
  activities (`fix-ci`, `fix-docs`) run `dontAsk` with explicit allow rules and no write token;
  `permission-mode: auto` there fails red, because under the launcher's subprocess env scrub the
  CLI starts in the default mode and prints "Permission mode forced to default", naming
  `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` and the `allowed_non_write_users` hardening (Claude Code
  2.1.304 in [run 39723040443](https://github.com/melodic-software/claude-code-plugins/actions/runs/39723040443/job/119640730523)
  and a local probe at 2.1.326, 2026-11-17). The scrub stays on, so no CI lane runs in auto
  mode. Recheck when a Claude Code release changes how the scrub sets the permission mode. All
  run under the hardening in
  [ADR 0049](../../../docs/adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md),
  which also covers the untrusted-text risk for them.
- **`--permission-prompts none`.** A host run on 2026-10-28 (Claude Code 2.1.312,
  the denial probe record of `/session-flow:continue-in-background`)
  launched `claude --bg --permission-mode auto` without that flag: one classifier denial came back
  to the session as a tool error and it went on to its next step. What a `--bg` lane does with the
  flag is UNVERIFIED.
- **Pointer:** for the flag, fetch
  [CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags) live.
- **As of:** 2026-11-01.
- **Recheck trigger:** that page's `--permission-prompts` row changes.

**A `/loop` lane in an interactive session is attended-only.** Someone must be watching the
session and able to stop it. Such a lane runs unattended only under the owner exemption below
while it holds; after that, an unattended local lane needs an `L2` launch or runs as a CI lane.

**Owner exemption below `L2`.** Local unattended runs need the `L2` isolation floor
([isolation ladder, "Local lanes"](../../../plugins/autonomy/reference/guardrails/isolation-ladder.md#local-lanes)).
The owner granted this exemption from that floor on 2026-11-18:

- **Paths:** `/loop` lanes in an interactive session; the `claude-oom-notify` job in the
  provisioning repository; and the `lanes` launcher's `--bg` launches, its `run-once` pass and its
  restart consumer.
- **Ends:** when this repository has no open issues and no open pull requests. The `L2` floor then
  applies to these paths again.
- **Still required:** no path uses bypass mode or `--dangerously-skip-permissions`. The lane
  launches keep the permission modes this section records.

**Launch options.** An unattended Claude Code launch passes this set, drawn from what the lanes
launcher builds. Other headless launchers adopt it when next touched. A flag whose effect no probe
has shown stays out of the table. The lanes launcher also passes `--permission-prompts none` on
`--bg` launches; that use stays until a probe settles the UNVERIFIED bullet above.

| Option | Applies to | Value |
|---|---|---|
| `--permission-mode` | Every launch | By lane kind, per the bullets above: `auto` for local lanes, `dontAsk` for CI lanes |
| `--model` | Every launch whose lane sets a model | The lane's configured model |
| `--effort` | Every launch | The lane's configured effort |
| `-n <name>` | `--bg` launches | The lane's name |
| `--permission-prompts none` | `-p` launches on Claude Code 2.1.259 or later | Passed; older CLIs reject the flag |
