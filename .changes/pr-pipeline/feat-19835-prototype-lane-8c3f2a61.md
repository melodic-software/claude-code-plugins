---
bump: minor
---

### Added

- The `work-prototype-issue` lane builds or updates a throwaway prototype on synthetic data when a listed human or intake (the lanes App) sets an issue's Work status to `needs-prototype`. Its no-model gate runs `check-trusted-trigger` with `require-kind: human` and stops a run unless the counted Work status is `needs-prototype` and the issue was written by a listed human or the lanes App with no untrusted-provenance hold, and one round runs per issue at a time, each queued. The model legs (`work-prototype-issue-build.yml`) run sandboxed with no Bash and hold no write token; `Push Prototype` writes the files to the issue's folder on its dossier branch without force, and `Post Comment` links them only after the branch holds them. Nothing deploys a preview.
