---
bump: minor
---

### Changed

- The comment lint reads all staged files with one git call, so a commit waits less. The findings are the
  same.
- The comment lint also judges an extensionless file whose first line is a `# shellcheck shell=`
  directive for sh, bash or dash.

### Fixed

- A broken `automation.json`, or a comment setting there in the wrong form, no longer turns the comment
  lint off without a message. The commit fails with the setting, the rule and the fix. In CI, a change
  that repairs the setting is judged with the repaired value.
- With `doc_scope: public`, names added to a Python module's `__all__` with `+=`, `.extend` or `.append`,
  or by an annotated assignment, count as public.
- `/code-tidying:remove-comments` says that a key in `automation.json` wins over the same key in
  `comment-policy.yaml`, as the settings reader does.
