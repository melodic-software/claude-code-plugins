---
bump: patch
---


### Fixed

- `block-root-delete-target` grants the `$CLAUDE_JOB_DIR/tmp` allowance only to the session that job runs: the job directory's `state.json` must name the payload's `session_id` as its top-level `resumeSessionId`. A settings `env` block that names another job of the same user, a payload with no `session_id`, and a `state.json` that is not JSON or is over 64 KiB grant nothing.
- `block-root-delete-target` refuses a glob in a checkout whose matches reach the `.work` that holds its `.work/reaped` recovery store (`rm -rf <clone>/.w*`, and `rm -rf .w*`, `.work*` or `.[w]ork` from the checkout). A glob that misses that `.work`, or one in a checkout whose `.work` holds no store, is judged as before.
