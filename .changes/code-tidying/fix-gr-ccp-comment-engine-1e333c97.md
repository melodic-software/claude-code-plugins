---
bump: major
---

### Changed

- **Breaking:** the comment lint is stricter by default. It now runs the comment engine of
  [`melodic-software/standards`](https://github.com/melodic-software/standards/tree/main/components/lefthook/comment-lint)
  unchanged, so a commit hook and that repository's CI judge a comment alike. These comments passed
  before and fail now on a line a change adds:
  - `FIXME(#issue)`: use `TODO(#issue)`.
  - A `TODO` that names no issue, also beside a link or a directive.
  - A `region` or `endregion` marker without its partner.
  - Prose that only starts with a tool's name, such as `# mypy: we skip this`.
  - A comment that a change leaves in place after it removes the link or directive that let it pass
    (not in a merge).
  - A comment with `remove-comments-ignore` or `dissolve-comments-ignore`. The marker does nothing now:
    use `comment_lint_allow` for text that a tool reads. `/code-tidying:remove-comments` no longer keeps
    such a line.
  - A comment in a file whose header says `sync-managed by <tool>`. The marker counts only at the end of
    the line or before punctuation, `file`, `copy` or `from`.
  - An ordinary comment beside a PowerShell help block or in a C# collection expression.
  - A `{{/* */}}` template comment over more than one line.
  - A comment in a template that only prints a generated-file marker; the marker counts there inside
    `{{/* */}}`.
  - A comment in more file types, among them `.jq`, `.zsh`, `.service`, `.timer` and `.globalconfig`.
  - With `doc_scope: public`, a Go doc comment under `internal/` or on a member of `package main`.
  Migration: fix each comment as its finding says. For text that a tool reads, add a
  `comment_lint_allow` pattern with a source for it.
- A closing line after the findings names what is not a fix.
- A tool failure, such as a file the comment reader cannot read, exits 2 under `report` and `block`.
- **Breaking:** `standards_repository` in `source-control.yaml` wins over the repository's own
  `comment-policy.org.yaml`, and one that differs is named. Migration: move your own entries to
  `comment-policy.yaml` and delete the org file. `STANDARDS_DIR` counts only for
  `melodic-software/standards`.
- A key under `conventions.commentPolicy` in the root `automation.json` wins over the same key in
  `comment-policy.yaml`, and `conventions.standardsRepository` over `standards_repository`.
- `/code-tidying:setup` no longer counts a job that calls `pr-run-checks-go.yml` as a comment-lint job.
- More directives pass: selene, ESLint `eslint-env`, cSpell settings, and ShellCheck `source-path` and
  `extended-analysis`. A cgo `//export Name` line passes directly above the function it names.
- When neither jq nor Node.js can read `automation.json`, the message names the missing tool or file.

### Added

- `doc_scope` (`all`, `public`, `none`) and `doc_max_lines` in the team file say which doc comments may
  stay and how long one may be. Lines on a parameter, a result, an error or an example do not count.
  The comment lint fails any other, and `/code-tidying:remove-comments` removes or shortens it. Without the keys every doc comment passes, as before.
- The installed hook names a pygments version that differs from the pinned one.
