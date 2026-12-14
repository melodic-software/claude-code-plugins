---
bump: patch
---

### Fixed

- **`plan`: the after-approval branch-name check reads the convention files before naming a branch.** It reads each of `CONTRIBUTING.md`, `AGENTS.md`, `CLAUDE.md` and `.claude/rules/` that exists and names the file its prefix came from, so a `feature/` rule in `CONTRIBUTING.md` is no longer missed when `docs/conventions/` is absent.
- **Evals: 22 `interview` and `plan` cases grant Bash**, which the skills' pre-computed context lines need to load; without it every with-plugin run stopped on a Bash permission failure.
