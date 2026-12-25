---
bump: patch
---

### Fixed

- `block-pr-poller` no longer refuses a loop that sleeps and reads a pull request, or a `gh event listen` with a shorter event list, and no longer rewrites that list. One rule is left, on how often a watch reads GitHub: `gh run watch` needs `-i 20` or more (90 before), and `gh pr checks --watch` is refused only when it names an interval below 10 seconds or one that cannot be read.
- `block-foreground-wait` moves a foreground wait that runs `gh` to the background, as it does for other waits, instead of refusing it.
