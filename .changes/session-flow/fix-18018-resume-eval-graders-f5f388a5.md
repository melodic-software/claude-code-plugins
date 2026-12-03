---
bump: patch
---

### Fixed

- resume-eval `file_regex` also reads files a reader edited in the run's worktrees
- resume-eval reindex and purge graders accept `make -C <dir>`; the stale-github-fact hold grader accepts "didn't merge" and a PR number inside a Markdown link
- resume-eval `{head}` in a case's gh fixture and history expands to the seeded commit, so re-skipped-rule reports CI on a commit the repository holds
- a resume-eval batch stops when the `--root` or `--tmpdir` filesystem has under 10 GB free
