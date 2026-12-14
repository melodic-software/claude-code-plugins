---
bump: minor
---

### Added

- `rule-title-case` is a script rule, on by default: it flags title-case headings, leaving out code spans, acronyms and names the file uses mid-sentence. Turn it off with `disabled_rules`, or exempt files with `rule_allowed_paths`.
- `prose_extensions` config key: the file extensions a repository-wide scan and a directory target inside a repository read (default `md`).
- `/ai-slop:audit` takes prose pasted into the request.
- The rewrite guide covers false ranges and trailing-participle analysis, and the catalog lists the "whether you're an X or a Y" opener under `rule-mechanism-free-claims`.

### Changed

- `fix` on first-person personal writing returns its rewrites as proposals and skips the voice pass.
- `rule-negative-parallelism` also matches "not just X, it's Y".
- The `audit` description sends code to `/code-tidying:batch-simplify`.

### Fixed

- Wording rules match a contraction written with a curly apostrophe.
- `rule-negative-parallelism` no longer fires on "it" plus a verb that starts with s, as in "isn't set, it starts empty".
