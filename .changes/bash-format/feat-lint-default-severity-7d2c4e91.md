---
bump: minor
---

### Changed

- The pre-commit `lint` entry and `lint-full.sh` run ShellCheck at its default severity (`style`) instead of `warning`, so an `info` or `style` finding on an added line, such as SC2016, now blocks the commit. This matches the ci-workflows `shellcheck` action, which omits `--severity` by default. To silence a check, disable it in your `.shellcheckrc` or with a `# shellcheck disable=` directive.
