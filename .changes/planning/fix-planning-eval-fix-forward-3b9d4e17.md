---
bump: patch
---

### Fixed

- `/planning:interview` reads `ask_when` and `domain_docs` from `scripts/setting.mjs` in its pre-computed context, so a repository's `ask_when: stop-list` and `domain_docs: off` hold without walking the settings cascade. It hands a resolved system decision to `/architecture:adr` when the reply is recorded, before the assumption sweep or a new round. It still resolves the surface with `--unattended` when no round goes out, an unattended summary carries the coverage line `Unwanted-behavior and state-driven coverage went unexamined.` word for word, and every Decided line carries its fact and source.
- `/planning:plan` clears an approved plan's `superseded-by-plan` rows with `round.sh resolve ... reconfirm|restore`, never by hand.
- `/planning:interview`, `/planning:plan` and `/planning:design` open plugin files with Read and run each command as its own Bash call, since the own-folder gate denies a compound call that reads the plugin folder.
- Eval cases: the `no-bash-file-edit` grader and its samples are one source synced by `scripts/sync-shared-copies.sh`. The two ADR handoff cases are tagged `no-network`. `interview-readback-dictated-answer` gets `max_turns` 30 and `interview-term-clash-qualified-name` gets 40. `interview-stop-list-decides` accepts `your request` as a Decided line's source.
