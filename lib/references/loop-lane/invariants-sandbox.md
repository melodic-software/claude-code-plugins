# Loop-layer invariants: headless floor and sandbox

**Headless-config floor.** A headless lane launch never blocks on an interview and never reads run
config back from its own telemetry state block, which the lane can edit. The work-loop lane takes run
config from its launch args only; when the stop mode (`--drain` or `--standing`) is absent it stops
before any cycle work with a message naming the relaunch tokens, and only `shard`, `scope` and
`ordering` fall back to their defaults. The babysit loop takes launch args, then its tracked config
layer, then tier defaults, and logs the assumption. The interactive path may run a mini-interview and
offer to persist the answer; the headless path never waits on one.

**Lane-editable config and the four sandbox conditions.** Every local lane reads some config at run
time that the lane's own process could edit (audited in #7680). work-loop and attend-queue read
the tracker binding (`config/work-items.yaml`'s `tracker` mapping, or legacy `docs/conventions/work-items.yaml`) from the checkout, including the role labels that
admission matches on. The triage step they run reads `config/work-items.yaml` and
`config/pr-pipeline.yaml` (or legacy `docs/conventions/`) from the working tree when no `--config-ref` is given, and
both lanes read that `work-items.yaml` for `ai_disclaimer` the same way. The
babysit loop reads its `babysit_loop_*` keys from the `source-control` config's user-global,
team and local layers, and reads the team layer from the working tree when the checkout is the
target repository. A deny rule makes such a file read-only to a lane only when at least these four
conditions hold for that lane's session:

1. the sandbox is enabled
2. `allowUnsandboxedCommands` is `false`
3. no command that can write the file is listed in `excludedCommands`
4. every file-writing MCP tool the session loads is denied

The deny rule itself is an `Edit` deny on the file, which the sandbox merges into its own write
boundary; a sandbox `denyWrite` entry names the same path explicitly. The other escape surfaces,
such as `failIfUnavailable` and `filesystem.disabled`, are in the
`/harness-config:audit`'s escape-surface table,
which owns the full sandbox-boundary check. No tracked settings file or launch surface in this
repository sets these for a local lane. The `lanes` launcher starts each lane with
`--permission-mode auto` plus any per-lane `--settings` the operator adds. So treat each of these
files as lane-editable until that lane's launch meets every condition. Some bounds hold anyway, and
none of them depends on the sandbox:

- the unattended merge gate reads its rung at the pull request's base SHA
- the trusted internal bot list binds only from the target repository's default branch
- the binding's personal override accepts only lease, auth and `docs` keys, which keeps the personal override from
  reshaping team state but does not stop a lane editing the team binding itself

Pointer: when judging whether a deny rule stops a lane writing a file, fetch [Configure sandboxing](https://code.claude.com/docs/en/sandbox-setup#configure-sandboxing)
and [How permissions interact with sandboxing](https://code.claude.com/docs/en/permissions#how-permissions-interact-with-sandboxing)
live.

**Provider backoff (seam exit 8).** A tracker-seam exit 8, meaning the provider is unavailable or
secondary forge limits are hit under one credential, is handled as backoff-and-retry and counted as a **dirty** signal for
the adaptive cap: the cycle makes no further provider call, and the next try waits until the
provider's reset (`x-ratelimit-reset`, or `retry-after` when sent), never a retry loop.

**Snapshot drain exit.** The drain-exit condition is evaluated against a snapshot taken at cycle
start; new automated intake arriving mid-cycle is **reported, never chased**, so an item-producing
bot cannot hold a drain open indefinitely.
