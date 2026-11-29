---
bump: patch
---

### Fixed

- **`pull-request` keeps one event subscription per pull request and deletes it after merge or close.** Every `gh event listen` on a pull request passes one event-type set, `GH_PR_EVENT_TYPES` in `lib/gh.sh` (replaceable through `SOURCE_CONTROL_PR_EVENT_TYPES`), so `gh` reuses one subscription instead of opening one per set. The merge phase (4.5) and a monitor that ends on a merged or closed pull request delete that pull request's subscriptions, one literal `gh event subscription delete <id>` each, and the GitHub provider's API budget says to do the same for merged or closed pull requests on `Subscription limit exceeded`.
