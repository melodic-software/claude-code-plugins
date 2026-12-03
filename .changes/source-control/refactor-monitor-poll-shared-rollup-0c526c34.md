---
bump: patch
---

### Fixed

- `/source-control:pull-request monitor` (`monitor-poll.sh`) reads a commit's checks through the shared `lib/gh-reads-checks.sh commit-checks` rule: two apps posting one check name stay two checks, a commit status repeated for one context reports only its latest, and a rate-limit refusal of the checks read stops the watch before any further read.
