---
bump: patch
---

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- `commit-msg-convention` says when its resolver is missing instead of passing silently, and marks a resolver diagnostic cut at 300 bytes.
- The content scan names each file over 1 MiB that it did not read, so a large file is not committed or pushed unscanned without notice.
- `reference-verify.sh` fails and says nothing was checked when `hooks/run-guards.sh` is missing.
- The cli-flag refusal says the decline key clears this clone only, and that a CI job running the check reads no clone setting.
