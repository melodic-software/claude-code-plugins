# Split execution containment and action policy into two harness-agnostic seams

Static shell-text parsing cannot contain local filesystem writes without breaking ordinary work.
Replaying recorded tool calls against `main` (`cfd715fbb37`) refused 2,311 of 46,835 Bash calls
(4.9%, mostly false refusals) with 32 crashes and 32 of 132 PowerShell calls (24.2%), forcing the
owner to disable guardrails ([#23877](https://github.com/melodic-software/claude-code-plugins/issues/23877),
[standards#1714](https://github.com/melodic-software/standards/issues/1714)). By Rice's Theorem,
semantic properties of arbitrary Turing-complete shell programs are undecidable statically; chasing
parser edge cases cannot converge.

Safety enforcement therefore splits into two decoupled, harness-agnostic capability seams with zero
vendor or harness lock-in:

- **`ExecutionSandbox` (OS-enforced local containment).** Owns local filesystem and shell write
  containment at runtime with zero static-parser false refusals. Core policy declares writable
  roots, protected paths, scratch roots, and network egress as harness-independent data; pluggable
  OS adapters enforce it in the kernel or runtime (Linux `bubblewrap`, `Landlock`, `seccomp-bpf`;
  macOS `Seatbelt`; Windows restricted tokens or WSL2;
  [`@anthropic-ai/sandbox-runtime`](https://github.com/anthropic-experimental/sandbox-runtime),
  [sandboxing](https://code.claude.com/docs/en/sandboxing), or `codex sandbox`).
- **`ActionPolicy` (thin pre-action boundary enforcement).** Owns only non-sandboxable remote,
  control-plane, and hook-integrity boundaries where the process legitimately holds write or API
  credentials: remote git destructive mutations, git hook bypasses (`--no-verify`, `core.hooksPath`,
  skip variables, removing active hooks), GitHub control-plane mutations (hold labels, merge-queue
  bypasses), and credential egress. Shared policy modules emit verdicts and telemetry behind thin
  per-harness adapters, with paired refuse and allowed-case tests.

## Considered options

- **Keep expanding static shell, `jq`, and PowerShell parsers.** Rejected: undecidable by Rice's
  Theorem, causing recurring false refusals and bypass churn.
- **Rely on OS sandboxing alone.** Rejected: a sandbox permitting workspace writes and API calls
  cannot stop force-pushes, hook bypasses, hold-label lifts, or secret posts.
- **Couple containment or policy to one harness.** Rejected: creates vendor lock-in and duplicates
  drifting rules across harnesses.

## Consequences

- Open static-parser edge-case backlog items are superseded rather than expanded; existing local
  static guards freeze as interim defense-in-depth until retired per platform as OS sandboxing
  lands.
- Guardrails work focuses strictly on `ExecutionSandbox` adapters, non-sandboxable `ActionPolicy`
  boundaries, shared telemetry, and replay-verified precision.
