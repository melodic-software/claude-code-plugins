---
bump: patch
---

### Changed

- `/playwright:playwright` uses the snapshot each command already returns, and takes another only when the page changed on its own or a ref is refused. The `update` action now maps every upstream section to the page that holds it.
