---
bump: patch
---

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` also block a skip of the shared groups that hold a content scan (`standards-lint`, `standards-pipeline`, tag `lint`) and of the shared workflow security scan (`standards-zizmor`, tags `actions` and `zizmor`). A skip of one other job in such a group, such as `standards-lint-js`, stays allowed.
