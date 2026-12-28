---
bump: patch
---

### Fixed

- Read clustered `gh` short flags the way `gh` does, so `gh pr review 1 -cF-`,
  `gh pr create -dF body.md` and their siblings are scanned like `-c -F -` and
  `-d -F body.md`. The GitHub post guards skipped those body files and stdin
  bodies before.
