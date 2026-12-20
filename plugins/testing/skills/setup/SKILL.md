---
description: "Check (read-only) or apply repo testing config (docs/conventions/testing.yaml): can't-fail rules, test-lint audit, and hook skips. Re-runnable."
argument-hint: "[check|apply]"
user-invocable: true
disable-model-invocation: true
---

# Setup

## Purpose

`/testing:audit` and the opt-in `test-weaken` hook (in the `testing-hooks` plugin) find tests by the shipped adapters' filename globs
and judge them by the shipped rule levels. This skill shows what a repository changed about that
through the testing config, and writes it. `check` changes nothing; `apply` runs `check`,
asks, writes, and runs `check` again. No argument means `check`.

It never edits `CLAUDE.md` or `AGENTS.md`. The instruction line is printed for you to paste.

## The config

The testing config resolves across the config-cascade layers, in order: the team layer and
`<root>/<home>/testing.local.yaml`, where `<root>` is the scanned file's git toplevel, else
`${CLAUDE_PROJECT_DIR}`, and `<home>` is the convention home (`docs/conventions` by default). The
team layer is `<root>/<home>/testing.yaml`. Without it, the team layer is the `yaml config` block
in `<root>/<home>/testing.md`, a legacy layer: when both exist, `testing.yaml` wins and the
resolver prints a warning naming both. Lists concatenate across layers; a later layer's
scalar overrides. The format is the adapters' YAML subset in every file; a glob that starts with
`*` must be single-quoted. `<home>/testing.yaml` also holds `/testing:run-e2e`'s `e2e_driver`,
`reuse_running_instance`, `browser_driver`, `map_unit`, `map_entry_points`, `map_report_order`,
`file_findings` and `file_findings_floor`, and `/testing:write`'s `tdd_refactor_step` and
`first_test`, which the scan ignores.

Config locations across all plugins: [config locations](../../reference/config-locations.md).

The keys:

```yaml
adapters:
  disable: [py-unittest]         # wins over enable; a non-empty enable list is an allowlist
paths:
  exclude: ['legacy/**']         # relative to the repo root; ** crosses /, * does not
  include: ['build/**/*.test.ts'] # reaches pruned folders; an adapter must still claim the file
adapter_dirs: [tools/test-adapters]  # consumer adapters, same schema as the shipped ones
extend:
  js-vitest:
    files: ['*.it.ts']           # appended to that adapter's list field
rules:
  rule-weak-oracle: off          # off drops, warn reports without gating, error gates --check
  test-weaken-block: error       # test-weaken hook: deny an added skip or a removed test
```

The opt-in `test-weaken` hook, shipped by the `testing-hooks` plugin, runs before a Write or Edit to a test file and names what it removes:
test blocks, assertions, a changed expected value, or an added skip. By default it only tells the
agent. With `test-weaken-block: error`, an added skip or a removed test block is
denied until the edit carries a `test-change: <reason>` comment; removed assertions and changed
expected values are never denied. The agent can write that marker itself: it makes the reason
visible to reviewers, it does not prove the reason.

Removals (`adapters.disable`, `paths.exclude`, `rules ... off`) apply inside the scanner, so the
audit goes quiet with no plugin change; an excluded path or a disabled adapter silences
`test-weaken` too. Additions reach the audit at once; `test-weaken` covers only the shipped globs.

## The test judge

The judge that asks where each changed test's expected value came from runs on demand, as
`/testing:audit --judge`, and in `/source-control:pull-request` (if enabled) prep. It has no plugin option and
no hook.

## `check` (read-only)

Run the script and show its output as it prints:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/setup.sh" check
```

It exits 0 with no finding, 1 when a test-lint rule is missing, 2 when a layer does not resolve
(the file and line are on stderr). Its four sections:

1. **config**: the resolved records, or the note that no layer exists.
2. **lint**: one row per rule for each language the repository's tracked test files use. The script
   reads the lint config as text: a rule named there, or its plugin referenced beside a recommended
   config, reads as present. Treat a `PRESENT` row from the recommended-config path as likely rather
   than proven, and say so. A `FINDING` is a gap to report, not a neutral absence. The rules:
   - JS/TS: `jest/valid-expect` (eslint-plugin-jest), `vitest/valid-expect` (`@vitest/eslint-plugin`),
     `playwright/missing-playwright-await` and `playwright/no-focused-test` (eslint-plugin-playwright).
     Which config each sits in is its rule page's to state:
     [jest/valid-expect](https://github.com/jest-community/eslint-plugin-jest/blob/main/docs/rules/valid-expect.md),
     [vitest/valid-expect](https://github.com/vitest-dev/eslint-plugin-vitest/blob/main/docs/rules/valid-expect.md),
     [playwright/missing-playwright-await](https://github.com/playwright-community/eslint-plugin-playwright/blob/main/docs/rules/missing-playwright-await.md),
     [playwright/no-focused-test](https://github.com/playwright-community/eslint-plugin-playwright/blob/main/docs/rules/no-focused-test.md).
     As of 2026-11-10; recheck when a plugin release note moves one of these rules out of its
     recommended config or renames it.
   - C#: `xUnit2021` (xunit.analyzers, which the check counts as present through an `xunit` or <!-- portability-ok: R6 kept-adapter check - setup.sh analyzer detection -->
     `xunit.v3` reference) and `NUnit2009` (NUnit.Analyzers, which the check requires as its own
     reference). Packaging: [xUnit2021](https://xunit.net/xunit.analyzers/rules/xUnit2021) and
     [NUnit2009](https://docs.nunit.org/articles/nunit-analyzers/NUnit2009.html). As of 2026-11-10;
     recheck when an xunit or NUnit release note changes how the analyzers are packaged.
   - Python: ruff `PLR0124`, `PT011` and `F631`. The check counts `PLR0124` and `F631` as on with no
     `select`, `PT011` as off, and a `select` as replacing the defaults with prefix matching
     (`setup.sh` `ruff_rule`). Pointer: [ruff settings § lint.select](https://docs.astral.sh/ruff/settings/#lint_select)
     and the rule pages for [PLR0124](https://docs.astral.sh/ruff/rules/comparison-with-itself/),
     [PT011](https://docs.astral.sh/ruff/rules/pytest-raises-too-broad/) and
     [F631](https://docs.astral.sh/ruff/rules/assert-tuple/). As of 2026-11-10; recheck when a ruff
     release note changes the default rule set.
   - Bash, PowerShell and Go: no maintained rule. For a can't-fail test pattern in one of these
     languages, name the call `/corrections:codify "<the test pattern>"` (if enabled) for the user to run;
     `check` builds no mechanism. Hand `/corrections:codify` (if enabled)
     the choice of mechanism; it picks the strongest rung of the enforcement ladder that can
     decide the rule and proves the check. When the `corrections` plugin is not enabled, propose the
     strongest mechanism that can decide the rule: a change that makes the mistake impossible first,
     then a check that blocks it, then a test, and an instruction only when nothing a machine runs
     can decide it. Say that the `corrections` plugin is not enabled, so the proposal is unproven.
   - Any other detected language: named with `setup has no lint check for this language`, not a
     finding. For a can't-fail test pattern in that language, name the call
     `/corrections:codify "<the test pattern>"` (if enabled) for the user to run; `check` builds no mechanism.
     Hand `/corrections:codify` (if enabled) the choice of mechanism; it picks the strongest rung
     of the enforcement ladder that can decide the rule and proves the check. When the
     `corrections` plugin is not enabled, propose the strongest mechanism that can decide the rule:
     a change that makes the mistake impossible first, then a check that blocks it, then a test,
     and an instruction only when nothing a machine runs can decide it.
     Say that the `corrections` plugin is not enabled, so the proposal is unproven.
3. **instruction**: the optional line, naming one file Claude Code loads at the repository
   root: `CLAUDE.md`, else `.claude/CLAUDE.md`, else `CLAUDE.local.md`, else `AGENTS.md`, else `CLAUDE.md` in
   `${CLAUDE_CONFIG_DIR:-~/.claude}` (the script's order). Which files load, and when `AGENTS.md` is
   read: [memory § When Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md). Offer it as a pointer: it
   names the `testing:test-value` skill and, when `docs/conventions/testing.md` exists, adds a line
   pointing at that team file; do not paste it anywhere. A test rule a check could decide goes to
   `/corrections:codify "<the test pattern>"` (if enabled) instead of the instruction line, named for the user
   behind the same availability gate and fallback as the lint rows above.
4. **hook-entry**: a `none:` line saying test-quality findings come from `/testing:audit`, not a
   per-edit hook, then, when a consumer glob matches no shipped `test-weaken` row, a line naming
   those globs: the audit scans them, `test-weaken` skips them. No settings entry is printed.
5. **Retired conventions**, when this plugin ships `retirements.yaml`: run
   `bash "${CLAUDE_PLUGIN_ROOT}/lib/check-retirements.sh" --manifest "${CLAUDE_PLUGIN_ROOT}/retirements.yaml"`.
   Exit 0 → PASS. Exit 1 → one finding per TSV row: `migrate` is FAIL, `delete`/`remove-line`
   WARN, `report-only` INFO; remediation is `apply`. Exit 2 → FAIL, never silent. Bash unavailable
   → report the step UNKNOWN with remediation, never green.

## `apply`

1. Run `check` and summarize the effective config before proposing a change. Nothing already
   configured is dropped without the user confirming.
2. Ask only what the repository cannot answer: folders or files to leave out, test files the
   shipped globs miss (and which adapter reads them), adapters to turn off, rule levels.
3. Write the team layer with the answers. The script writes the team file in use:
   `<home>/testing.yaml` whole (keeping its `e2e_driver`, `reuse_running_instance`, `browser_driver`,
   `map_unit`, `map_entry_points`, `map_report_order`, `file_findings`, `file_findings_floor`,
   `tdd_refactor_step` and `first_test` lines and its `pixel_tolerance` block), else the body of the `yaml config` block in `<home>/testing.md` (the rest of
   that file stays); with neither, it creates `<home>/testing.yaml`. It keeps the result
   only when it resolves and writes nothing else; pass every value the team layer should hold, the
   existing ones included:

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/setup.sh" apply \
     --exclude 'legacy/**' --extend js-vitest.files='*.it.ts' --rule weak-oracle=warn
   ```

   Flags: `--include`, `--exclude`, `--enable`, `--disable`, `--adapter-dir`,
   `--extend <id>.<field>=<value>`, `--rule <rule>=off|warn|error`, each repeatable.
4. Run `check` again. Offer `git add` for the file
   `apply` printed and a commit, and run each only when the user accepts. Personal overrides go in
   `<home>/testing.local.yaml`, which should be gitignored. `check` also prints the optional line
   to paste into `CLAUDE.md` or `AGENTS.md` that points at `docs/conventions/testing.md` when that
   file exists; a test rule a check could decide goes to `/corrections:codify` (if enabled) instead, as
   `check`'s instruction section says.
5. **Retired-convention cleanup.** After normal convergence, re-run detection; per finding,
   individually gated: `delete`/`remove-line` → show the operator what would go, confirm, then
   `--clean <id>` (adding `--apply` for machine-scope records), report what was removed; `migrate`
   → carry content per the record's `successor`, confirm, then `--clean <id> --i-migrated`. Re-run
   detection last and report the final state. Repeated declines route to the finding-suppression
   convention, never a new consumer-side file.

## Next

/testing:audit
Runs the scan with the config this skill wrote.

## What this skill does not do

- Edit `CLAUDE.md`, `AGENTS.md`, `.claude/settings.json`, or any lint config. It prints what to add.
- Install a lint plugin or analyzer.
- Run the audit. That is `/testing:audit`.
