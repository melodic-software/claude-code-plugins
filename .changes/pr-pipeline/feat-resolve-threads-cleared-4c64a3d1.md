---
bump: minor
---

### Added

- `resolve-threads.mjs` resolves a review lane's thread with a new `cleared` verdict. The lane's newest summary comment at the current head must name the thread's root on a `cleared: <thread root link>` line, read every changed file and report `0 finding(s)`. That holds even for a CRITICAL thread and for a thread our own actors replied in (people on the trusted-actor list, the lanes App, the review bots). A thread whose reviewer text names a `review-threads.lane-cleared.never-clear` term (by default: token, secret, credential, password, private key, signing key, api key, ssh key, account, billing, cost, spend; `GITHUB_TOKEN` matches `token`) stays open. `review-threads.lane-cleared.resolve: false` restores the old rule. Each cleared resolve is logged with the lane and head.
- `pr-dispatch-feedback.yml` sends an `address-feedback` round with the new `cleared-head` input when a review run leaves no round to send and an owner PR still has a thread its lane cleared at the head. The round runs only `resolve-feedback-threads`, and only for a thread that rule would resolve; `resolve: false` sends none.
