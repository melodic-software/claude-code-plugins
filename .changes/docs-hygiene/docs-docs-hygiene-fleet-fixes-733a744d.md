---
bump: patch
---

### Changed

- `/docs-hygiene:audit-encapsulation`, `/docs-hygiene:extract-ssot`, `/docs-hygiene:write-for-agents` and `/docs-hygiene:write-for-humans`: the "Why this skill exists" section is now "Scope", with its motivation narration cut.
- `/docs-hygiene:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- `/docs-hygiene:audit-noise`: the persist-findings adapter cites the detector-findings contract for the destination instead of restating it.
- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- `/docs-hygiene:audit-encapsulation`: the detector flags a heading-anchor cite into any file of another skill, not only `SKILL.md#`, and a `file:line` cited as evidence in an ADR or upstream record counts as KIND-1 meta-prose.

### Fixed

- `/docs-hygiene:audit-noise`: the table branch of the `enum-list` shape needs a slash-command token at a word start, so a table row that names a repository path (`plugins/x/y.md`) no longer reports `enum-list`.
- `/docs-hygiene:audit-noise`: the repo-wide audit's default corpus leaves out every `fixtures/` directory, `testdata/` and `__fixtures__/`, not only `evals/fixtures/`.
- `/docs-hygiene:compress` audit: flavor-token density counts only prose outside fenced code, blockquotes, inline code and one-line quoted spans, so a file whose flavor words sit in quotations is no longer classified COMPRESS.
- `/docs-hygiene:compress`: target-validation gate 5 skips any path with an `evals/` segment (eval prompts, graders and fixtures) in an enumerated target set, and the repo-wide sweep's default top 10 takes only COMPRESS rows that pass that gate.
