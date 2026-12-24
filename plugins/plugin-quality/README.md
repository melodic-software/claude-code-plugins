# plugin-quality

A Claude Code plugin for **post-use behavioral audits** of other plugins' components. You used a
skill, hook, agent, command, or config surface and something felt off, or you just want to know
whether it actually does what it claims. `/plugin-quality:audit <plugin>[:<component>]` runs a
six-step audit and ends by filing a work item for the plugin maintainers, never with you patching
their repo mid-session.

- **Audit skill** (`skills/audit`), the six-step hub:
  1. Evidence capture on the main thread, into a durable, compaction-proof packet.
  2. Map and ground in the fresh `auditor` subagent, with every claim about harness behavior that a
     finding depends on verified against current official docs, and a ledger of errors, improvements, quality of life
     and standards alignment per component.
  3. Persist-check on the returned findings, then a blindspot pass and candidates.
  4. Interactive contract lock: scope, severity, and assumptions, written into the packet.
  5. Optional review integrations, used only when present and each with a stated fallback, including a research gate: a claim or
     remediation without a checked research line is emitted as `needs-decision`, never `agent-ready`.
  6. Emit to the resolved sink behind an unconditional draft+confirm gate.
  One further mode, operator-invoked only: `/plugin-quality:audit session` discovers the
  plugins and skills the session used (from its `session-flow` running-retro ledger), confirms the list with
  you, and audits the union. A finding with no session artifact is listed as `unfiled`, and a
  suggested change is filed agent-ready only with a checked source record, otherwise as needs-decision.
  `/session-flow:workflow` offers the `session` mode at wrap-up when a plugin skill ran.
- **Auditor agent** (`agents/auditor.md`), the fresh-context specialist for steps 2–3. Tools:
  Read/Grep/Glob/WebFetch plus Bash and Write. Bash is there for `claude plugin validate`,
  config-resolution probes, and the fetch ladder's rung-1 `scripts/fetch-docs.sh` read of the
  raw-markdown docs channel, not mutation. That script also stores the page in the shared
  user-scope docs cache, its own store. Write is for the evidence packet only.
- **Reference corpus** (`skills/audit/reference/`), the recurring-concerns checklist plus five
  component-type lenses (hook, skill, agent, command, config). Extending coverage means adding one file
  and one index row; the hub itself stays the same size.
- **Config** (`reference/config.md`). A convention doc at the consumer's convention home
  (`<home>/plugin-quality/README.md`, bound by the config-cascade pointer line; sink, zone
  behavior, repo-map overrides), with a documented sink ladder and markdown item schema. The
  retired dedicated-file layers are declared in `retirements.yaml` and detected by the shared
  `check-retirements.sh` helper, with a WARN-visible dual-read while the old tracked file
  persists.
- **Setup skill** (`skills/setup`). `check` (reports `gh` and the ACTING account, whether
  context-usage is present and the dispatch mode that follows from it, the convention-home binding
  and effective config with provenance, and retired-convention leftovers) / `apply` (converges the pointer-line region and the topic doc, plus gated
  retirement cleanup).

## Context-gate (context-usage integration)

The audit consumes the `context-usage` plugin's per-session snapshots as a **soft dependency**:
a fresh snapshot routes packet handling, review dispatch, and evidence-flush timing by zone
(light / moderate / heavy); an absent or stale snapshot degrades to the moderate row with a
visible notice. Deep analysis always runs in a fresh subagent either way. No context-usage
install is required. With one, a long-session audit adapts its handling as the context fills.

## Security posture

- **Egress**: exactly one publishing step, the emit to the resolved sink (`gh issue create`, or the
  configured tracker), gated by an unconditional confirm surface carrying the full draft, the target
  repo, and the acting account. No auto-file mode exists. Other outbound requests only read, such as
  the auditor's documentation fetches (`fetch-docs.sh` with `curl`, and `WebFetch`), the
  `gh auth status` identity check, and the `gh api` read of a repository's standards.
- **Untrusted content**: audited plugin source, manifests, and registrations are data, never
  instructions, a directive embedded in audited content is reported as a finding, backed by an
  anti-pattern eval.
- **Producer/consumer split**: the audit session never implements fixes in the audited repo.
- Evidence packets (session-derived data) live in `${CLAUDE_PLUGIN_DATA}` with 30-day retention.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install plugin-quality@melodic-software
```

Zero config works: moderate dispatch, sink resolved by inference or interview at emit time.
Run `/plugin-quality:setup check` to see which optional integrations are present; `setup apply` to bind the convention home
and pin a sink in the topic doc there.

## Requirements

`gh` (authenticated) for the issue sink. Optional; without it the ladder ends in a local
markdown item. `jq` for the context-gate probe and the auditor's `fetch-docs.sh` doc fetch.
Optional; without it dispatch is moderate. `curl` for that rung-1 raw-markdown doc fetch.
Optional; without `curl` or `jq` the auditor falls back to `WebFetch` and records the read as
rung 2, which still grounds a claim but never an absence. `python3` only for pages a publisher
serves as HTML; optional. Works on Git Bash (Windows), macOS, and Linux shells.

## License

MIT (SPDX-License-Identifier: MIT).
