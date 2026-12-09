---
bump: patch
---

### Fixed

- `/planning:setup`'s "does not do" list now names the convention-home offer's personal-override line in the root `.gitignore` as the one exception, matching what `apply` writes.
- `/planning:plan`'s branch-name check reads the repository's default branch from `origin/HEAD` instead of assuming `main` or `master`, advises a new branch instead of stopping, and takes the suggested name from the consumer's declared branch convention, falling back to `<type>/<topic-slug>`.
- `/planning:wayfind` and the config reference drop the owner-decision ids and dates from the `wayfind_*` settings tables.
- The `planning:plan-reviewer` agent no longer instructs a reasoning length.
- `/planning:interview` states its rules without all-caps pressure words; literal values keep their case.
- `/planning:devils-advocate` labels its example tables as illustrative rows and draws them from data, deployment and third-party API assumptions instead of hooks only.
