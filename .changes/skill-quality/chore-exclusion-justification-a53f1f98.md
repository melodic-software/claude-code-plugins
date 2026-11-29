---
bump: patch
---

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.

### Fixed

- `check-skill.sh` vendor byte-identity check (check 8) no longer fails a change to a dotfile under `vendor/`, such as its `.markdownlint-cli2.jsonc`: dotfiles are local tool config, already outside the content the upstream-sha hash covers.
