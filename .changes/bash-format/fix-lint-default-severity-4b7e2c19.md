---
bump: minor
---

### Changed

- The `lint` and `lint-full` git-hook entries run ShellCheck at its default severity (`style` and above) instead of `warning` and above, so an `info` or `style` finding on an added line now blocks, including the optional checks a `.shellcheckrc` enables (such as `check-set-e-suppressed`, SC2310). ShellCheck cannot set severity from an rcfile, so the hard-coded `-S warning` hid findings a CI ShellCheck run at the default severity reports.
