---
bump: minor
---

### Added

- The comment lint, `/code-tidying:remove-comments` and `/code-tidying:tidy` read the organization comment policy from the repository that `standards_repository` in `source-control.yaml` names, so a repository no longer needs its own `comment-policy.org.yaml`. A committed file still wins. They read a local checkout: `STANDARDS_DIR`, or the one lefthook keeps in the clone. With no checkout the settings say so and name the fix, and only the repository's own files apply.
