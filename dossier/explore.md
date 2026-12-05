# Explore: #21217, guardrails Bash PreToolUse wall time

Read-only exploration. Every claim cites `path:line`. I did not run git log or any timing. Current code shows no fix on main.

## Current state

Two guardrails rows fire on every Bash call. Each launches `node exec-bash.mjs`, which resolves bash and runs `run-guards.sh`. That is k=2 per row, per `docs/contracts/hook-budget/README.md:162-166`.

| Row | `hooks.json` lines | Matcher | Guards run |
|---|---|---|---|
| Dispatcher | `plugins/guardrails/hooks/hooks.json:95-139` | `Bash\|PowerShell` | 17 guards, with `--bps-seed`, `--bps-seeded`, `--lib lib/powershell/ps-command.sh`, `--max-substitutions 256`, `--max-command-len 16384` (lines 102-133) |
| Foreground-wait | `plugins/guardrails/hooks/hooks.json:140-157` | `Bash\|Monitor` | `block-foreground-wait.sh` only (line 151); its `timeout` is 10 and it sets no `onFailure` (line 153) |

- Neither row uses an `if` filter. A grep of `hooks.json` for `"if"` found nothing.
- A third row (lines 158-175, matcher `Monitor`) runs `block-pr-poller.sh`. It does not fire on Bash tool calls.
- The `PreSkillShellCommand` row (`hooks.json:206-252`) already merges `block-foreground-wait.sh` into the dispatcher args (line 243). The foreground guard therefore already runs inside the dispatcher for skill-injected commands.

## Where the time goes

**Launcher.** `lib/exec-bash.mjs` is the canonical copy, and `plugins/guardrails/hooks/exec-bash.mjs` is a per-plugin copy.
- The `--bps-seed` flag is at `lib/exec-bash.mjs:136`.
- Seeding only runs on Windows (`bpsSeedPlatform`, `lib/exec-bash.mjs:414`; gate filter at line 631).
- It buffers stdin and runs shfmt/jq work (`bpsSeed`, line 588). On Linux the flag is therefore a no-op.

**Dispatcher script.** `plugins/guardrails/hooks/run-guards.sh` sources 10 libraries before any guard runs (lines 45-64).
- It runs `hash jq` (line 66).
- It buffers stdin and primes the jq field cache (lines 131-173).
- It counts command substitutions (lines 175-347).
- It sources each guard in-process (lines 605-639). The guards are not separate forks.
- The 17 guards sit behind the `run-guards.sh` startup cost. The pre-skill-shell-command test notes the guards run through one dispatcher (`pre-skill-shell-command.test.sh:35-37`).

**Foreground-wait guard.** `plugins/guardrails/hooks/block-foreground-wait.sh` is the cheap row.
- It exits at line 22 unless the payload text contains `until` or `--watch`. That check is a bash pattern match.
- Even so, the row pays node start plus bash start plus 4 library sources (lines 11-18) before reaching line 22.
- The issue's own numbers (standalone, Linux) are about 55 ms for the dispatcher and about 37.5 ms for this row. Node cold start is 18 ms, so most of the foreground row's cost is launcher plus bash start.

**Parallelism.** The hook-budget doc says matching hooks run in parallel (`docs/contracts/hook-budget/README.md:34`). Merging the foreground row into the dispatcher therefore does not shorten the slowest row. It would cut one spawn of contention, and it risks lengthening the dispatcher.

## Constraints on merging the two rows

1. **Monitor coverage.** `plugins/guardrails/hooks/block-foreground-wait.test.sh:52` and `:99-101` pin the guard to a `Bash|Monitor` matcher. Their stated reason is that a Monitor command arrives as a Bash twin, so a Bash-only row cannot tell it from a foreground call. `plugins/guardrails/README.md:105` says the same ("no Bash-only PreToolUse row runs it"). Folding the guard into the `Bash|PowerShell` row breaks that test. Reproducing the logic in the dispatcher would also need a Monitor-versus-Bash discriminator, which the payload may not carry. The Monitor twin reaches the Bash row as `tool_name` Bash, per `bash-row-parity.test.sh:76-83`.
2. **Matcher shape.** A merged row would need matcher `Bash|PowerShell|Monitor`. The dispatcher's `--lib lib/powershell/ps-command.sh` option and the PowerShell guards would then also fire on Monitor, which widens blast radius. `run-guards.sh:517` only loads libs for non-Bash tools.
3. **Fail posture.** The dispatcher row has `onFailure: block`, which `plugins/guardrails/hooks/onfailure-rows.test.sh` pins (hook-budget doc `README.md:317`). The foreground row does not set it. Merging would make a launch failure on a Monitor call deny it, which the doc rejects for the Monitor poller row (`README.md:336`).
4. **Guard-requires.** `plugins/guardrails/hooks/guard-requires.sh:21` and `:43` list the guard's jq field needs. The dispatcher's `PRIME_FILTERS` (`run-guards.sh:133-137`) lacks `.tool_input.run_in_background`, so the guard's second `hook::jq_fields` (`block-foreground-wait.sh:41`) would miss the cache and fork jq. This matters only when `until` or `--watch` is present, which is rare.
5. **Rule 2.** The budget never relaxes to absorb overage (`docs/contracts/hook-budget/README.md:521-523`). Any change must lower spawns or wall time without raising a ceiling.

## Options, cheapest first

- **A. `if` filters on the foreground row.** A prefilter that skips node when the command has no `until` or `--watch` would give k=0 on almost every call. This is the largest win. A permission-rule-style `if` such as `Bash(*until*)` only matches a command prefix or glob, so it needs checking against the hooks docs. Pointer: fetch https://code.claude.com/docs/en/hooks live for the `if` semantics. `docs/contracts/hook-budget/README.md:27` cites the `if` non-match as k=0. Caveat: `if` on a Monitor call. The `Monitor` tool's input shape is `Monitor(...)`, per the "Match Monitor commands" section cited in `plugins/guardrails/README.md:105`. The filter must still cover Monitor's `until` loops, because the guard passes Monitor commands, so Monitor needs no coverage here. Verify that before relying on it.
- **B. `--skip-unless-stdin-contains`.** The launcher has this flag (`docs/contracts/hook-budget/README.md:195`), but the doc forbids it on a blocking guard row (lines 152-154, 346-347) because a stdin stall fails open. The foreground row is blocking (exit 2), so B is not allowed here without changing the contract.
- **C. Merge into the dispatcher.** Blocked by constraints 1-3 unless Monitor coverage moves elsewhere.
- **D. Trim dispatcher startup.** Fewer libraries sourced up front in `run-guards.sh:45-64`, or lazy-sourcing. This is a larger change with parity-test risk. Measure first with `RUN_GUARDS_PROFILE` (`run-guards.sh:577-580`).
- **E. Lighter launcher.** A Node-native prefilter in `exec-bash.mjs` for the foreground row that exits before resolving bash. It must keep `--fail-closed --require-verdict` semantics.

## Tests and ratchets to keep green

- `plugins/guardrails/hooks/bash-row-parity.test.sh`: runs every Bash/PowerShell/Monitor row against recorded fixtures (`fixtures/bash-row-parity.expected.linux.jsonl`, via `:22`). It is the "no guard is skipped" check. It also models the Monitor twin (`:76-83`).
- `plugins/guardrails/hooks/block-foreground-wait.test.sh`: pins the matcher (`:99-101`) and the Monitor twin (`:52`).
- `plugins/guardrails/hooks/pre-skill-shell-command.test.sh:35-37`: asserts the skill row's args equal the PreToolUse dispatcher's plus `block-foreground-wait.sh`. Any change to the dispatcher args must stay in step.
- `plugins/guardrails/hooks/onfailure-rows.test.sh`: pins which rows set `onFailure`.
- `plugins/guardrails/hooks/exec-bash.test.sh` and `run-guards.test.sh:733` (the guard list).
- `.performance/ratchets.json`: spawn counts via `scripts/hook-census.sh`. Lines 12 and 19 show the guardrails census entries. A change that lowers a count must lower the ceiling in the same PR with `ratchet.py propose-tighten --write` (`docs/contracts/hook-budget/README.md:53-54`). The ratchets grep returned no `block-foreground-wait` entry, so check whether the foreground row has a census or strace budget.
- Docs to update: `docs/contracts/hook-budget/README.md` (record figures, including Windows), `plugins/guardrails/README.md:105`, and `plugins/guardrails/CHANGELOG.md`.

## Gaps

- I took no measurements. The acceptance criteria need `claude --debug` runs on Linux and Windows. A CI runner cannot produce the Windows figures.
- Whether a hook `if` can express "command contains until or --watch" for both Bash and Monitor is unverified. Check the live hooks docs.
- I did not find the ratchet entries that cover the foreground row. Confirm in `.performance/ratchets.json`.
