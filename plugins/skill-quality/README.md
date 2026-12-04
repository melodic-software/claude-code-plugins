# skill-quality

A Claude Code plugin for **skill-authoring QA**: it runs a static, deterministic contract gate over a
skill directory, reports the shared listing-budget estimate across a set of skills, and validates a
skill's `evals.json` against a bundled schema plus a deterministic eval-quality lint, and scores
description-driven auto-invocation probes (`measure-invocation`). Default paths invoke no model.
The same checks run identically in a session, a pre-commit hook, or CI.

The drift static analysis catches best is a rewrite silently dropping a `description` trigger
phrase, which can degrade a skill's auto-invocation. Check 3 compares the trigger phrases against
`HEAD` and warns on each dropped phrase. It is advisory and never fails the run: a drop is often a
deliberate consolidation of near-synonym triggers into a named intent category, so the warning asks
the reviewer to confirm the description still names that intent, or to restore the phrase.

| Skill | What it does |
|---|---|
| `/skill-quality:check` | Runs the contract gate (`check`), reports the shared listing budget (`listing-budget`), schema-validates and quality-lints evals (`validate-evals`), or scores description auto-invocation probes (`measure-invocation`). |
| `/skill-quality:setup` | Check-only: resolves and verifies the skills directory and prints the guidance for routing a non-default `skills_root` change through Claude Code. |

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install skill-quality@melodic-software
```

## Checks

`check` runs `check-skill.sh`. Thirty checks, reported as `FAIL:` (blocking) or `WARN:` (advisory).
Other files cite them by number, as `check-skill.sh check N`:

| N | Check |
|---|---|
| 1 | Frontmatter parses, `description` present, `name` rules |
| 2 | `description` + `when_to_use` within the listing-entry cap |
| 2b | `description` alone within the spec field maximum |
| 3 | Trigger-keyword preservation vs the base ref (advisory; skips `disable-model-invocation: true`, downgrades lexically covered drops to INFO) |
| 4 | `SKILL.md` under the line cap |
| 5 | Cited skill-internal files resolve; no backslash separators |
| 6 | markdownlint clean |
| 7 | `scripts/*.test.sh` pass |
| 8 | `vendor/` unchanged unless paired with an `upstream-version` bump |
| 9 | Stale-tracking metadata keys preserved |
| 10 | Retired; numbering kept stable |
| 11 | Gotchas surface present |
| 12 | `description` carries "Use when" phrasing (inverted for `disable-model-invocation: true`, which expects a concise `<= 150`-char summary without triggers) |
| 13 | No committed cache or build artifacts |
| 14 | `evals/evals.json` presence |
| 15 | Companion spoke directories referenced from `SKILL.md` |
| 16 | `metadata.category` present (INFO) |
| 17 | Vendor-backed `metadata.synced` under 180 days old |
| 18 | Precompute opportunity for `!` injection |
| 19 | `shell:` declared for bash-only `!` injections |
| 20 | `!`-injected commands carry a fallback |
| 21 | Fresh-eyes declaration conformance |
| 22 | `metadata.summary` length |
| 23 | Completion-criteria signal on a numbered procedure |
| 24 | `disable-model-invocation` stated explicitly |
| 25 | Description and verb-contract polarity |
| 26 | Long spoke files carry a table of contents |
| 27 | `## Next` successor section |
| 28 | Every `metadata` key is in `scripts/metadata-registry.txt` |
| 29 | No bare `#N` history reference |
| 30 | Skill size |
| 31 | A `${user_config.KEY}` condition with no fallback |

In detail:

- Frontmatter parses; `description` present; a declared `name` is kebab-case and matches the skill
  directory (in a plugin skill it also WARNs as redundant, because the field defaults to the directory).
  A plain (unquoted, non-block) `description` that contains `": "` or a line ending in `:` on any
  line FAILs: that is a YAML mapping indicator, and this check holds every skill's frontmatter to
  parsing. A quoted or block scalar may contain the indicator. `compatibility`, when
  present, is held to the Agent Skills spec's length range and FAILs outside it. Absence is
  success. The effective name (the declared field, else the directory leaf) is held to the spec's
  `name` length cap (FAIL) and WARNs when it carries `anthropic` or `claude`, a Skills API upload
  rule rather than a spec rule. Claude Code enforces neither name rule, so both are portability
  findings.
  - **Record**: `NAME_MAX_LEN` (64) comes from the spec's `name` field and its `skills-ref`
    validator; the reserved words are a Skills API upload rule. Claude Code 2.1.263 loaded an
    88-codepoint name containing `claude` (2026-09-11), so the length limb is a portability FAIL
    and the word limb a WARN. **As of**: 2026-09-10. **Recheck trigger**: the validator gaining a
    word list, the upload rules changing, or a Claude Code release rejecting either form.
  - **Pointer**: for how Claude Code loads a skill whose frontmatter does not parse, fetch
    <https://code.claude.com/docs/en/skills#frontmatter-reference> live.
  - **Pointer**: when a `compatibility`, `name`, or reserved-word finding is in doubt, fetch
    <https://agentskills.io/specification#compatibility-field>,
    <https://agentskills.io/specification#name-field> and
    <https://platform.claude.com/docs/en/build-with-claude/skills-guide#creating-a-skill> live.
- `description` + `when_to_use` within the **per-skill** listing-entry cap. A different, narrower
  limit from the shared budget below.
  - **Record**: `DESC_CHAR_CAP` (1536) is the harness default of `skillListingMaxDescChars`,
    counting the `" - "` joiner when `when_to_use` is set. `check-listing-budget.sh` encodes the
    same cap, the 0.01 budget fraction and the 8000-character fallback from the pages below; its
    200000- and 1000000-token windows and 4 characters per token are this plugin's assumptions.
    **As of**: 2026-10-11. **Recheck trigger**: any of these pages moving a default.
  - **Pointer**: for the cap's default, fetch
    <https://code.claude.com/docs/en/settings-reference#skilllistingmaxdescchars> live.
- `description` alone within the Agent Skills spec's `description` field maximum, counted in
  **codepoints**. A separate limit at a separate layer from the listing-entry cap above: a
  description can sit under the combined cap and still breach the field maximum on its own. Over
  the maximum FAILs;
  within 32 codepoints of it WARNs, naming the skill and how much room is left, so an author sees
  the ceiling before the next added trigger phrase hits it. Counted in codepoints, not bytes, so a
  non-ASCII description is measured the way the spec states the limit.
  `CHECK_SKILL_DESC_FIELD_BASELINE=<file>` records skills whose breach predates the FAIL, one
  repo-relative skill path per line; those downgrade to a WARN, and a row whose skill no longer
  breaches FAILs as stale, so the list can only shrink.
  - **Pointer**: for the field maximum, fetch
    <https://agentskills.io/specification#description-field> live.
- Trigger-keyword preservation vs `HEAD` (advisory: a dropped phrase warns naming it and never
  fails the run; a phrase moved to a sibling skill warns naming the host; a dropped phrase whose
  non-stopword tokens of length >= 2 remain in the updated positive description downgrades to
  `INFO`; skipped for `disable-model-invocation: true` skills and new, uncommitted skills).
- `SKILL.md` within the line cap (`LINE_HARD_CAP` in `scripts/check-skill.sh`), counted over the
  whole file: this check's stricter reading of official guidance on `SKILL.md` length.
  - **Record**: the platform best-practices page and the Claude Code skills page disagree on what
    the 500 lines cover; whole-file is the stricter reading, so a skill that passes satisfies
    both. Neither enforces it: Claude Code 2.1.263 loaded a 608-line `SKILL.md` (2026-09-11).
    **As of**: 2026-10-11. **Recheck trigger**: either page moving the number or its scope, or a
    Claude Code release rejecting a long file.
  - **Pointer**: for the number and what it covers, fetch
    <https://code.claude.com/docs/en/skills#add-supporting-files> live.
- Backtick- and link-cited skill-internal supporting files resolve. When a path that misses instead
  resolves under a sibling skill, the finding names that sibling and the
  `${CLAUDE_PLUGIN_ROOT}/skills/<sibling>/...` cross-skill form, while keeping the hand-verify
  caveat (the sibling hit is evidence, not proof: paths can collide). A cited path with a backslash
  separator (`scripts\helper.py`), in SKILL.md or in any markdown spoke under `reference/`,
  `references/`, or `context/`, FAILs outright, naming the citing file and the forward-slash
  form, so a path authored on Windows loads on every platform.
  - **Pointer**: for which component paths Claude Code rejects at load, fetch
    <https://code.claude.com/docs/en/plugins/loading#paths-that-escape-the-plugin-directory> live.
- `markdownlint-cli2` clean (advisory-skips when `npx` is absent).
- `scripts/*.test.sh` pass where present and inside the current repository. Known limit: if a
  home-directory repository tracks a file inside an installed plugin's skills root, untracked
  tests beside it run.
- Vendored `vendor/` byte-identical vs `HEAD`; stale-tracking metadata keys preserved; sync age.
  A `vendor/` change passes only when the same change bumps `metadata.upstream-version`, or bumps
  `metadata.upstream-sha` to the content hash the check recomputes offline: SHA-256 of the one file
  under `vendor/` (dotfiles left out) with CR bytes removed, or, with several files, SHA-256 of their
  `<sha>  <path under vendor/>` lines sorted bytewise. A sync script writes that hash of the files
  as committed, after any stripping. A sha bump that does not match fails, naming both hashes.
  The hash proves `vendor/` matches its recorded value, not that it came from upstream: anyone
  editing `vendor/` can recompute it. It catches an accidental unpaired edit, not a deliberate one;
  provenance rests on reviewing the diff and on the skill's own content tests.
- Gotchas surface present; model-invoked `description` carries `Use when` phrasing while
  `disable-model-invocation: true` skills are exempt and instead warn when carrying trigger
  phrasing (`Use when`, quoted triggers, or `when_to_use`) or exceeding 150 chars; no committed
  cache artifacts;
  action-router skills without evals WARN (FAIL with `--require-evals` for any shape unless a plugin suite case lists the skill's directory name in a one-line `tags: [...]`, or a recorded skip exists in `scripts/evals-warrant-exemptions.txt`); companion spoke
  dirs are referenced.
- Precompute opportunity (advisory). A fenced shell block gathers read-only context the skill could
  inline at load time via [`!` injection](https://code.claude.com/docs/en/skills#inject-dynamic-context)
  instead of a per-invocation tool call.
- `!`-injection portability. Bash-only syntax without a `shell:` declaration fails; portable-looking
  but undeclared warns; an injected command with no `|| <fallback>` continuation warns.
- Fresh-eyes declaration conformance. Same-context judgment language (a curated, advisory heuristic)
  expects fresh-context delegation wording or a `fresh-eyes-exempt` directive nearby; malformed or
  reason-less directives fail. Contract: `skills/check/reference/fresh-eyes-declarations.md`.
- `metadata.summary` within 100 Unicode codepoints. The key is the generated skill cheat
  sheet's row source; the cap keeps rows scannable. An absent key is no finding.
- Completion-criteria signal (advisory). A numbered procedure of three or more steps with
  no observable done-condition token.
- Explicit invocation mode. Marketplace plugin skills must state
  `disable-model-invocation`; elsewhere a missing key warns.
- Description/verb-contract polarity (`FAIL:`, blocking). The description lead contradicts the
  Naming verb contract or the body (read-only vs mutate). `--fix` in the listing is the
  compliant override shape.
- Long spoke files carry a table of contents (advisory). A markdown file under `reference/`,
  `references/`, or `context/`, at any depth, over 300 lines whose first 40 lines hold fewer than
  three `](#` in-page anchor links warns, naming the file. The threshold is the bundled skill-creator's; the
  100-to-300 band stays with `docs-hygiene:audit-progressive-disclosure`, whose TOC heuristic
  this check mirrors.
- Routing sections (advisory). A `## Next` placed after `## Gotchas` or last in the file warns,
  as does a single bullet, a bullet naming no skill or more than one, a bullet with no
  `<result>:` lead, the unsure-reader `/session-flow:workflow` bullet, or operative-chain
  phrasing. A `## Related` bullet not in `<condition>: /plugin:skill` form, a skill token under
  `## See also`, and an existing skill named without its slash in the description warn too. Absence is an INFO note, because most skills are terminal,
  except on a stage-bearing skill: a `metadata.workflow-stage` of `explore`, `research`, `plan`,
  `implement`, `test`, `review`, `verify`, `pr`, or `retro` with no `## Next` and no `Handoff`,
  `Routing`, `Integration`, or `Skill chaining` heading warns. `interview`, `prd` and `design` are not
  in that list, because those skills route through the artifacts they write.
- Registered metadata keys (advisory). Each `metadata:` key must appear in
  `scripts/metadata-registry.txt`, one `<key><TAB><consumer>` line naming what reads it; a key
  missing from the registry warns. `/playbooks:skill-authoring` (`## Metadata`) owns the rule.
- No history references in the `SKILL.md` body (advisory). A bare `#N` such as `See PR #1234` or
  `TODO(#9)` warns with its line numbers. Code spans, fenced blocks, a cross-repo
  `owner/repo#N`, link anchors, a bare `#N` whose block of lines also cites N upstream (as
  `owner/repo#N` or an `/issues/N` or `/pull/N` URL, the way a pointer record names its upstream
  bug), and any block that carries an as-of date and a recheck trigger (a stored-value record) are
  exempt. Reference files are not checked.
  `/playbooks:skill-authoring` (`## History and provenance`) owns the rule.
- Skill size (advisory). A `description` over the `description_warn` setting (default 350
  characters) or a `SKILL.md` body (the lines after the frontmatter) over 160 lines warns; 419 and
  160 are the largest in [mattpocock/skills](https://github.com/mattpocock/skills) at commit
  `6fd9479`, measured 2026-10-06, and his medians (130 characters, 70 lines) and maxes print as
  INFO. Recheck when a re-measure of that repository moves them. A description over the `description_target`
  setting (default 250) prints as INFO. The 1,024-character field maximum (check 2b) is fixed and
  is not a setting; see [Settings](#settings). Growth of the description or body against `CHECK_SKILL_BASE_REF`, or the merge-base
  with `origin` when that is unset, also warns; with no base, or for a new skill, the growth half
  is skipped with an INFO. A `SKILL.md` above the 5,000-token router cap also warns; the count
  is an estimate, whole-file characters divided by 4 and rounded up, and prints as INFO under the
  cap. `/playbooks:skill-authoring` (`## Descriptions`, `## Body`) owns the rule.
- Settings tokens as conditions (`FAIL:`, blocking where a baseline applies). A sentence with `when`, `if` or `unless`
  before a `${user_config.KEY}` token that is its subject (`is true`, `is on`, `is false`)
  fails unless the same sentence states what an unexpanded token means, e.g. "(unexpanded, empty,
  or any other value means `false`)", or describes substitution itself: an unset key can arrive
  as the literal token, which is neither true nor false. Reads `SKILL.md` and every other skill
  `.md`, prose only (frontmatter, fenced blocks, `evals/` and `vendor/` are skipped).
  `scripts/settings-token-baseline.txt` (or `CHECK_SKILL_SETTINGS_TOKEN_BASELINE=<file>`) records
  files whose hits predate the check, one `<repo-relative path> <hit count>` per line; those WARN
  while the count holds, and a rise, a fall or a zero FAILs, so the list can only shrink. The
  default file applies only when the checker runs from the repository holding the skill, which is
  this marketplace checking its own skills. Anywhere else, a consumer repository or a plain tree
  such as a plugin-cache install, every hit is a `WARN:`; point
  `CHECK_SKILL_SETTINGS_TOKEN_BASELINE` at your own baseline file (an empty file lists nothing) to
  make the check blocking.

`listing-budget` runs `check-listing-budget.sh`. An always-advisory report on the **shared** budget
every loaded skill draws from together (`skillListingBudgetFraction`). This is the aggregate limit
`check`'s per-skill cap above does not cover: nothing else in the gate checks it, so a
marketplace's skill count can silently overflow the live listing with no local signal. It never
asserts a live value it cannot observe (the model's context window and a consumer's settings are
both unknowable statically). It reports against a documented, overridable default and always
exits 0.

- **Pointer**: for the budget's basis, default, and override, fetch
  <https://code.claude.com/docs/en/settings-reference#skilllistingbudgetfraction> and
  <https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short> live.

Only **listing-eligible** skills are counted: the report skips a skill with
`disable-model-invocation: true`, so a description that never reaches the listing does not inflate
the aggregate. A consumer's `skillOverrides` can free further description characters, which
repository content cannot reveal, so the reported figure is an upper bound for anyone who sets it.

A root named `skills` also counts the plugin workflows in the `workflows/` directory beside it,
each as its `meta` `description` and `whenToUse` joined the way a skill's two fields are, and
prints a `WARN:` for each workflow whose combined text is over the `description_warn` setting.
`check` reads only `SKILL.md`, so this is the one length check a workflow gets, and it reaches
only a workflow beside a `skills` root: a plugin that ships `workflows/` with no `skills/`
directory has its workflows neither counted nor checked. A field the reader cannot measure whole
(a constant in a `+` concatenation, a template literal holding `${}`, a missing `description`)
gets a `Note:` on stderr. Lengths are code points, the unit `check` uses, and a root given twice
under two spellings is counted once.

- **Pointer**: for which skills' descriptions reach the listing, fetch
  <https://code.claude.com/docs/en/skills#control-who-invokes-a-skill> and
  <https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings> live.

`check` also takes one or more skills roots as positionals, so several trees are gated in one run.
Each root is walked on its own under its own header and the run ends with a single
`N passed, M failed` rollup. Nothing is pooled across roots: the cross-skill scans (trigger-move,
sibling-ref, plugin-root detection) stay per root, and pooling is `listing-budget`'s job precisely
because the budget it reports is the shared one.

```shell
/skill-quality:check my-skill                  # gate one skill
/skill-quality:check                           # gate every skill under the resolved root
/skill-quality:check plugins/*/skills          # gate every skill under each plugin's root
/skill-quality:check validate-evals my-skill   # schema-check + quality-lint evals.json
/skill-quality:check listing-budget            # report the shared budget over the resolved root
/skill-quality:check listing-budget plugins/*/skills  # pool every plugin's root into one aggregate
/skill-quality:check measure-invocation        # score description auto-invocation probes
```

## Skills directory is never baked in

The checker resolves the skills root through the convention-resolution ladder, first hit wins:

1. `${user_config.skills_root}`. Set only when your skills live outside `.claude/skills`.
2. `${CLAUDE_PROJECT_DIR}/.claude/skills`. The conventional default.

`CHECK_SKILL_SKILLS_ROOT` is honored as a one-run environment override the checker reads directly;
the setup skill neither writes nor persists it. When your skills live at the default location, no
configuration is needed:

```shell
/skill-quality:setup         # check-only: resolve + verify the skills directory (re-runnable);
                             # prints how to route a skills_root change through Claude Code
```

## Evals schema + quality lint

A skill's new evals are `case.yaml` cases in its plugin's `evals/` directory, written by
`/evals:design` and checked by `/evals:validate`. `validate-evals` checks the skill-creator file a
skill may still carry, `evals/evals.json`, against the bundled
`reference/evals.schema.json`. Every case requires `id`, `prompt`, and at least one non-empty
grading criterion: `expected_output`, `expectations`, or `assertions` (a case that cannot be
graded is not an eval); the rich form adds `name` (kebab-case) and `files`. Any case may add
`difficulty` (`hard` or `routine`), `why_hard` and `source`.
Evals are warranted, not mandatory. A skill shipping none is not a failure.

After the schema, `check-evals-quality.sh` (bash + jq) lints eval CONTENT deterministically.
`FAIL:` tier: duplicate case ids/names, empty criterion items, `files` fixture entries that
resolve to no path under the skill or evals directory. `WARN:` tier (advisory, exit 0): a case
carrying both `expectations` and `assertions`, identical prompt+files pairs, vague whole-item
phrasing ("the output is good"), a thin sole-criterion `expected_output`, a set with no
refusal/guardrail or anti-pattern case, and (Q4 prose) an empty `files` list with
path-shaped tokens in `prompt`/`expected_output` that resolve nowhere (silence with
`narration: true` or declare fixtures), and a `difficulty: hard` case with no `why_hard`. It
deliberately does not flag low case count. Run `--help` on the script for the full Q1-Q11 list; without `jq` it exits 2 and the schema verdict
stands alone.

## Requirements

- A skills root via `CHECK_SKILL_SKILLS_ROOT`, `CLAUDE_PROJECT_DIR`, or a git repository
  (last-resort default `.claude/skills`). Git-backed checks (trigger preservation, vendor
  identity, stale metadata, committed artifacts) skip with a note outside a repo so
  marketplace plugin-cache installs (plain trees) still run the rest of the gate.
- `npx` (Node) is optional; without it the markdownlint check downgrades to a warning and the other
  twenty-nine still run.

## Description-invocation probes

`measure-invocation` scores whether a skill's listing text would win the requests it should
(and stay quiet on the ones it should not). Default method is a deterministic lexical
listing-overlap floor; `emit-plugin-eval` writes `claude plugin eval` cases for a live run, 3 runs
per case by default (`--runs N`, or the `plugin_eval_runs` [setting](#settings)). `validate` warns on a should-trigger probe that copies 4 or more consecutive
listing words, and `compare` reports each trigger-rate delta with a 95% interval and says when it is
within noise.
Contract: [`reference/invocation-probes.md`](reference/invocation-probes.md).

```shell
bash plugins/skill-quality/scripts/measure-invocation.sh validate plugins/skill-quality/probes
bash plugins/skill-quality/scripts/measure-invocation.sh score plugins/skill-quality/probes
bash plugins/skill-quality/scripts/measure-invocation.sh compare \
  plugins/skill-quality/probes/baselines/listing-overlap.json /tmp/score.json
```

## Settings

`check-skill.sh` reads two repository settings for check 30, `check-listing-budget.sh` reads
`description_warn` for its workflow warning, and `measure-invocation.sh emit-plugin-eval` reads
one, from the convention home your `AGENTS.md` or `CLAUDE.md` pointer
region binds (`docs/conventions` when the repository binds none): the team file
`<home>/skill-quality.yaml`, then the personal, gitignored `<home>/skill-quality.local.yaml`. A later file wins key by key; with neither, the defaults apply.

| Key | Default | What it does |
| --- | --- | --- |
| `description_target` | `250` | A description longer than this prints an INFO line. |
| `description_warn` | `350` | A description longer than this warns. `listing-budget` also warns on a workflow whose `description` and `whenToUse`, joined by ` - `, are longer. |
| `plugin_eval_runs` | `3` | Runs per case `emit-plugin-eval` writes; `--runs N` beats it. |

```yaml
description_target: 200
description_warn: 300
```

The description values are whole numbers from 1 to 1,024; `plugin_eval_runs` is from 1 to
999,999. A file that holds any other value, or does not parse, is named in a WARN and ignored for that key, so the default applies unless a later file
sets a valid value. The 1,024-character field maximum (check 2b) is fixed. A repository whose
pointer region records `declined` uses the defaults. The schema is
`schemas/skill-quality.schema.json`.

## Configuration

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `skills_root` | directory | *(none)* | Directory holding your skills (each a subdirectory with a SKILL.md). When unset, resolves to .claude/skills under the project root. Set this only when your skills live elsewhere. |

### How to set these

Set the options above for `skill-quality@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->
