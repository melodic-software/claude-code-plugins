---
bump: minor
---

### Added

- Intake's triage verdict can send an issue to `needs-prototype` in place of `ready`: `apply-verdict.mjs` writes that Work status, posts a verdict comment saying so, and runs no admission. A flag still holds the issue at `needs-owner-decision` first.
- The `work-prototype-issue` lane builds a throwaway prototype on synthetic data for an issue whose counted Work status is `needs-prototype`, started by a listed human's or intake's field change, and updates it on each listed human's comment from every listed human's comment so far. Its no-model gate stops a run from anyone else, the lane's own comment included, and one round runs per issue at a time. The model legs (`work-prototype-issue-build.yml`) run sandboxed with no Bash and hold no write token; `Push Prototype` writes the files to the issue's folder on its dossier branch without force, and `Post Comment` links them only after the branch holds them. Nothing deploys a preview.
- `check-trusted-trigger` takes an `issue_comment` event in its actor-only mode, holding the commenter to the same listed-human check as an `issues` sender.
