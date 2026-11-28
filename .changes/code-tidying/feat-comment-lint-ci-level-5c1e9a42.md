---
bump: minor
---

### Added

- `comment-lint-ci.sh --level <head> <base>` prints the `comment_lint` level the merge base's
  settings give (`off`, `report` or `block`) and runs no lint, so a CI step can skip installing the
  lint's dependencies when the level is `off`.
- `comment-lint-ci-scan.py` reports two more caller forms: `action`, a GitHub Actions step using an
  action directory named `check-comment-lint`, and `reusable`, a job calling a reusable
  `pr-run-checks.yml` or `pr-run-checks-go.yml` whose `with:` does not set `comment-lint: false`.
  `/code-tidying:setup check` reports either as PASS instead of `no-caller`.
