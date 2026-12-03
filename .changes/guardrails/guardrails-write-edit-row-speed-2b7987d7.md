---
bump: patch
---

### Changed

- The secret guard on Write, Edit and NotebookEdit no longer starts grep for content that holds none of the fixed text every secret pattern needs (`AKIA`, `ghp_`, `-----BEGIN` and the rest, listed beside each pattern in `lib/secret-detection/secret-patterns.sh`), and decides such content before its path checks. A clean edit skips the grep process and, for a file in the project under a temp directory with a short Windows name, two `cygpath` processes; on one Windows host the row's p50 on a clean Write or Edit drops by about a fifth. Content holding any of that text, or longer than 32,768 characters, is scanned by grep as before. The git hooks and the Bash guard that share the library skip grep the same way. Every verdict is unchanged; `hooks/write-row-parity.test.sh` pins the Write, Edit and NotebookEdit rows' decisions and messages on 180 payloads (#20557).
