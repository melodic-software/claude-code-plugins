---
bump: patch
---

### Changed

- The babysit-prs rate guard reads its default limits from the shared files that the checkout fetches (`shared-files.json`), not from a copy in `.github/actions/log-api-budget`. When the file is missing, no GitHub call is sent and the message names the command that fetches it.
