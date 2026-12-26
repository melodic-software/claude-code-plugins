# Focus area: self-update

The recursive focus area: tidy operating on its own plugin files. **Maintainer-facing:** valid only in a working-tree checkout of this plugin (the marketplace clone, or a directory loaded via `--plugin-dir`), never against an installed marketplace copy. **This focus area is permanently manual-merge.** The risk profile is unique: a bad change here can disable the safety mechanisms that protect every other focus area.

## Scope

```text
skills/*/SKILL.md
skills/*/actions/**.md
skills/*/areas/**.md
skills/*/templates/**.md
skills/*/reference/**.md
skills/*/context/**.md
```

(Paths relative to the plugin root of the working-tree checkout.)

## Watch-for patterns

Restricted to the safest tidyings only, with no behavioral grammar changes, no exclusion-list edits, and no Action Router edits:

- **Beck 5, Reading Order**: within SKILL.md body sections, fix flow issues (e.g., "Gotchas" placed before "Workflow", where Workflow should come first)
- **Beck 14, Explaining Comments**: a watch-for pattern whose intent is non-obvious, when Beck 14's posture rule allows the addition ([../reference/tidyings.md](../reference/tidyings.md)). Only ADD; never remove existing explanatory text
- **Beck 15, Delete Redundant Comments**: remove paragraphs that restate the section heading
- **Typo fixes**: straightforward typo corrections in prose. Not in frontmatter (HARD-EXCLUDED), not in code-shaped content (CLI commands, glob patterns)
- **P-2, Stale cross-reference repair**: references to files that have moved within the plugin

## Area-specific extra exclusions (SELF-UPDATE EXTRA HARD)

In addition to global HARD/SOFT, this focus area has an extra-HARD list that gates all its modifications. Read `reference/exclusions.md` SELF-UPDATE EXTRA HARD section in full before any edit.

Summary of what this focus area cannot modify, even though the files are technically in scope:

- **All skill frontmatter**, every field, in every `skills/*/SKILL.md` this plugin ships
- **The HARD/SOFT exclusion lists themselves** in `reference/exclusions.md`: the safety net cannot tidy itself
- **The Action Router section** of `SKILL.md`: the argument grammar is a contract with users
- **The Workflow phase list**: phase names and order are part of the contract; renumbering or renaming changes behavior
- **The Focus area catalog + area-resolution sections**: the `.claude/tidy-areas/` consumer contract is a published interface
- **Focus area scope globs**: every focus area file's `## Scope` block
- **Watch-for tidying lists**: the focus area files' `## Watch-for patterns` blocks
- **`<plugin-root>/reference/pr-scope-budget.md`**: a generated copy of the shared PR scope budget convention; its numbers change in the convention, never in a tidy

If during a self-update run you find drift in any of the EXTRA HARD areas: **clean exit, no PR, report what was found to the user.** The user reviews and decides.

## Verification commands

```bash
npx markdownlint-cli2 <changed .md files>
bash skills/tidy/scripts/open-pr-count.test.sh    # if the script changed (it shouldn't in this focus area)
```

Markdown lint does not cover the frontmatter parse contract, so run this fence check from the plugin root. How Claude Code reads a SKILL.md's frontmatter block: [Frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference).

```bash
# Stdlib-only (no PyYAML): confirms each SKILL.md's `---` fences are present and the frontmatter between them is non-empty.
python -c "import glob,sys; bad=[p for p in glob.glob('skills/*/SKILL.md') if (lambda s: len(s)!=3 or s[0] or not s[1].strip())(open(p,encoding='utf-8').read().split('---',2))]; sys.exit('broken frontmatter: '+', '.join(bad)) if bad else print('OK')"
```

## Conventional Commits type

`chore(tidy):`. Example title: `chore(tidy): self-update — fix typos in focus area file headers`.

## Preferred research sources

- **Anthropic skill-authoring best-practices guide**: start at [Checklist for effective Skills](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#checklist-for-effective-skills) and follow it to the section a candidate touches.
- **Kent Beck, *Tidy First?***: when a candidate's structural-vs-behavioral classification is uncertain
