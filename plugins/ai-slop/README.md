# ai-slop

Detects and removes AI-writing tells ("slop") in checked-in markdown prose, commit messages, PR bodies, interface copy and pasted prose.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install ai-slop@melodic-software
```

## Skills

- `/ai-slop:audit [target]` reports AI-writing tells in the target (default: the whole repo's
  tracked markdown; `commit [rev]`, `pr-body` and `copy <files>` audit a commit message, a pull
  request body or interface strings, and prose pasted into the request is audited as given).
  Read-only. `fix` as an explicit argument applies rewrites behind a semantic-diff guard; on
  first-person personal writing it returns them as proposals.
- `/ai-slop:audit user-scope [memory]` audits the user-level Claude Code markdown
  (`CLAUDE.md`, rules, skills, commands, agents, output styles) under `CLAUDE_CONFIG_DIR`,
  else `~/.claude`; `memory` adds auto memory and agent memory.
- `/ai-slop:setup` configures the consumer repo: exemption paths, word-list tuning, thresholds.

Plugin commands are namespaced, so a bare `/ai-slop` is not a command; the audit is
`/ai-slop:audit`.

## How it detects

Two layers:

1. A deterministic detector (`skills/audit/scripts/detect.sh`) for mechanical tells: em dashes
   (zero-tolerance by default), emoji formatting, AI vocabulary density, negative parallelisms,
   chatbot phrases, filler phrases, stacked hedging, citation artifacts, title-case headings, and more.
2. A judgment rubric applied by the skill for tells no script can rule on: superficial analysis,
   promotional tone, vague attribution, false ranges, colon crutches,
   abstract metaphor jargon, figures of speech standing in for facts, over-compressed prose,
   mechanism-free claims. Significance inflation, chatbot phrases and stacked hedging are in both
   layers: the script reports their stock phrases, and the rubric reports what it cannot match.

The rule inventory in [`skills/audit/reference/catalog.md`](skills/audit/reference/catalog.md) is
distilled from Wikipedia's
["Signs of AI writing"](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing)
(revision-pinned), plus a section of general-prose
additions for writing outside Wikipedia, each placed against the Wikipedia entries in the
catalog's overlap map. Fix-time rewrite guidance (plain
speech, substitution guardrails, adding voice) lives in
[`skills/audit/reference/rewrite-guide.md`](skills/audit/reference/rewrite-guide.md), which the
`fix` action applies.

Detector output names every exempted file (`Declined:` rows with a cause: excluded glob or
file marker) alongside per-rule declined counts, so an exemption is always visible, never
silent. Script findings persist to the review findings relay via
`skills/audit/scripts/emit-findings.sh`, which composes the findings file deterministically
from detector output; the skill resolves the destination and the producer-contract gate first
(see [`skills/audit/context/persist-findings.md`](skills/audit/context/persist-findings.md)).

## Configuration

The team layer is `docs/conventions/ai-slop.yaml` and the personal layer is
`docs/conventions/ai-slop.local.yaml` (gitignored), validated by the plugin's
[`schemas/ai-slop.schema.json`](schemas/ai-slop.schema.json) and resolved per the config-cascade
convention (team, then personal, refining it per key). Every key is a convention for the
repository's own markdown, so the plugin has no `userConfig` options. The convention
home is the one the repository binds in its instruction file, `docs/conventions` by default. The
audit does not read `.claude/ai-slop.json`, `.claude/ai-slop.local.json`, or
`~/.claude/ai-slop.json`; `/ai-slop:setup` writes the YAML layers.

```yaml
excluded_paths: ["docs/legacy/**"]
prose_extensions: ["md"]
em_dash_allowed_paths: ["docs/style-guide.md"]
rule_allowed_paths:
  rule-ai-vocabulary: ["docs/marketing/**"]
vocab_add: ["utilize"]
vocab_remove: ["landscape"]
phrase_add: ["chef.s kiss architecture"]
phrase_remove: ["(the|my) honest take"]
disabled_rules: ["rule-emoji-formatting"]
thresholds:
  ai_vocabulary: 3.0
  copulative_avoidance: 4.0
```

`--show-config` ends each effective value with `[layer: <file>]`, the layer that supplied it, or
`[layer: default]` when none did.

`verification` (`off`, `light`, `standard`, `strict`; default `light`) and `verification_skills`
(a skill name to a level, beating `verification`) set how much independent checking `/ai-slop:audit`
runs: under `light` and `off` its fix flow dispatches no semantic-diff subagent. They are read by
`lib/read-verification.sh` from the team file at the default branch only, never the personal layer
or `--show-config`, so a branch cannot lower them
([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md)).

`excluded_paths` defaults to `["**/evals/**", "**/fixtures/**"]`, keeping eval suites and test
fixtures out of prose scans unless a repository overrides the key. Setting `excluded_paths` in a
config layer replaces the default list whole; setting `excluded_paths: []` clears it and scans
those paths too.

`prose_extensions` lists the file extensions, without the dot, that a repository-wide scan and a
directory target inside a repository read; the default is `md`, and an empty list keeps it. A
directory outside a repository is read for `md` only. Every file is read as markdown, so
adding `mdx` can report imports, JSX and expressions as prose. A file named as a target is scanned
whatever its extension.

A path that is or passes through a symlink inside a repository is read only when it resolves to a
file that repository tracks, however it reached the scan. A link to a file or directory outside the
repository, to an ignored file or into the git directory is skipped, and each skipped path is named
on stderr; to audit the file it leads to, pass that file's own path. A filesystem walk outside a
repository lists no symlinks.

`rule-title-case` flags title-case headings and is on by default. A repository whose style guide asks
for title case, or whose prose linter already checks heading capitalization, lists it in
`disabled_rules`.

`phrase_add`/`phrase_remove` tune the model-era phrase roster (`rule-model-era-phrases`, the
catalog's "Model-era additions" section). Fragments are whole EREs: spaces allowed,
apostrophes spelled `.` (the detector's phrase convention), metacharacters live. Each key
replaces wholesale per config layer, like `vocab_add`. A fragment that is not a valid ERE, or
an empty one, is skipped with a stderr note rather than allowed to flood the rule or silently
disable it; removing every shipped phrase leaves the rule inert. `phrase_remove` matches the
shipped fragments verbatim (the shipped roster is listed by `--show-config`). Every list key
(the path lists, `prose_extensions`, `disabled_rules`, `vocab_*`, `phrase_*`) replaces keyed on the key being
present: an explicit `[]` in a later layer clears an inherited list, and a config layer that
fails to parse whole (for example one caught mid-write) is refused rather than partially applied.

`rule_allowed_paths` exempts ONE rule on the named globs and counts the file as declined for
that rule. It is the proportionate closure when a whole document legitimately trips a single
rule (a density verdict especially, which no line marker can quiet). A later layer replaces one
rule's globs at a time, and an explicit `[]` for a rule clears it. `em_dash_allowed_paths`
is the older spelling of the same thing for `rule-em-dash` and stays supported.

Every path-list key takes shell case-match globs: globs starting with `/` match the absolute path,
and all other globs match the repo-relative path. `*` and `**` both cross `/` (there is no
gitignore-style single-level `*`), so `docs/*.md` also matches `docs/guides/deep.md`, and a leading
`**/` matches both at the repository root and in subdirectories. Spell the glob for the subtree you
mean, not the directory level.

Leading YAML frontmatter (`---` on line 1 closed by `---` or `...`) is skipped before prose slop
checks run, so metadata patterns and frontmatter fields do not trigger prose findings. An unclosed
leading `---` is treated as ordinary markdown so prose below it stays scanned.

In-file opt-outs: `<!-- ai-slop-ignore -->` on a line exempts that line;
`<!-- ai-slop-ignore-start -->` and `<!-- ai-slop-ignore-end -->` fence a block;
`<!-- ai-slop-ignore-file -->` exempts the whole file. Every form takes an
optional `: reason` (`<!-- ai-slop-ignore: quotes the tell it documents -->`),
which the fix flow's suppression outcome expects; a reason may not contain `>`.
Exempted candidates are counted as declined, never silently dropped.

Markers are the LAST resort, not the first: the detector's quotation exemption already keeps
wording rules out of blockquotes, double-quoted spans, and inline code spans, so quoted source
text and mentions of a tell need no marker. Writing about the phrase `in order to` in
backticks or quotes never fires the filler rule. Typography rules (em dash, curly artifacts,
emoji formatting, citation tokens, tracking parameters) still scan quoted material, because
byte residue is a defect wherever it sits.

## Updating the model-era inventory

The catalog's "Model-era additions (repo-owned)" section is the evolving layer: when a new
model generation introduces a tic, it is added there first. The workflow, in order:

1. **Catalog entry first.** Add the tell to the section with its era, model attribution, and
   an honest evidence grade: `locally-observed` (you saw it; nobody has documented it),
   `community-attested` (independent sources document it), or `measured` (a frequency
   measurement backs it). The grade gates placement. A `locally-observed` phrase is
   `recorded-only` or a rubric cue, never a shipped script rule (the test suite asserts this).
2. **Detector second, measurement first.** A `community-attested`+ phrase joins the shipped
   `MODEL_PHRASES` roster in `detect.sh` only in an ANCHORED form measured at (or near) zero
   hits on a real technical corpus; a vocabulary word joins the density list only through the
   measured-narrowing gate (density gate quiet on legitimate files, firing on files with genuine
   residue). Until then the closure for a repo that wants it is `phrase_add`/`vocab_add`.
3. **Record third.** Date the addition in the section's model-era record with its sources, and
   add the repo's release record for the plugin: a version bump plus CHANGELOG entry, or a
   changelog fragment where the repo uses them (see the repo's AGENTS.md). The record's recheck triggers (each release,
   each new frontier model, a second frequency pool) are when entries are promoted, demoted to
   Historical indicators, or handed to the upstream inventory if Wikipedia absorbs them.

Vocabulary candidates that have NOT passed the gate (single-pool measurements: `gating`,
`dedup`, `decisive`, `verdict`, `scaffolds`, `settles`, `handoff`, `genuinely`, `errored`,
`drift`, `silently`, `verbatim`, `canonical`) stay `recorded-only` in the catalog; a repo
whose corpus tolerates one adds it via `vocab_add`. Measured here, even the distinctive core
fired mostly on domain-literal prose. `pre-existing` is the one word that passed (the density
gate stayed quiet on all 61 files containing it) and ships in the default list.

The metaphor word-cues this layer added to the judgment rubric ("load-bearing", "seam") have
no config lever. No per-rule config key reaches a `v1: rubric` entry; `disabled_rules` and
`rule_allowed_paths` cover both halves of a rule that is in both layers. Rubric findings reach the
human report only.
The catalog entry's literal-sense boundary and its definition of saturation (in
`rule-abstract-metaphor-jargon`) are the only way to suppress a finding; a saturated cue is a fix-pass
decision for that repo, not a per-audit re-report.
