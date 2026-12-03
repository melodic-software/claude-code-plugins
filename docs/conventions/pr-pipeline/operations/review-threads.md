# Review threads

`review-threads.reviewer-ids` lists review bots, besides `claude[bot]` and the review lanes, whose
review threads `address-feedback` works exactly as the reviewer bot's (owner decision
2026-10-26): it fixes or explains each finding, `publish-feedback` resolves what it fixed, and
the trusted-person and human-gated rules above apply unchanged. A disputed listed bot's finding
is adjudicated as a code-review lane finding is, and Codex's own shields.io severity badge decides
nothing. The security judgment is the security-review lane's. A dispute is adjudicated only once
that lane has posted its reviewed-head marker for the head the bot reviewed and holds nothing. A
`critical-security` hold (its `claude-lane-hold` comment) on that head, or one posted after the
bot's review, on a later head, sends the dispute to a person as `feedback-question-security`.
Before the lane has reviewed the head, the dispute waits: the round escalates nothing and skips
`finding-stands`, so the next review completion or the scheduled sweep runs it again. At the
round cap such a finding goes to the fresh fixer round as a code-review lane finding does, unless
a trusted person directed it or the security-review lane held its head as `CRITICAL`, which goes
to a person ([Loop caps](loop-caps.md)). The bot's later comments in its thread
count as the reviewer bot's; anyone else's leaves the thread alone. A listed bot's thread that no
trusted person directed is worked only when the `@codex` request behind the bot's review came
from a person on the trusted-actor list. With no `@codex` comment, the review is automatic, and it
counts as asked for by whoever triggered it: the pull request's author on opening, or the actor of
a ready-for-review event. Every such event since the bot's previous review must be a trusted
person's or the lanes App's (`APP_SENDER_ID`). Any untrusted request or event since that review,
or none that can be read, leaves the thread for a person. So does a comment or review by anyone
else, apart from our own bots, that was edited since the window opened, or a deleted comment
of theirs, since either may have held a request. The reason is logged
(`codex-request-untrusted`, `codex-request-not-found`). A listed bot no comment can summon,
`github-advanced-security[bot]` (code scanning alerts, which it posts after each analysis of a
pushed head; `UNSUMMONED_REVIEWER_IDS` in `address-feedback.mjs`), needs no request: its thread is
worked when a trusted person or the lanes App opened the pull request, and logged with the same
reasons otherwise. The list is matched on the
account id GitHub records for each comment and its review, never on a login, so another account
using the same name matches nothing. The comment text stays data in every model prompt, as the
reviewer bot's does. This repository lists `chatgpt-codex-connector[bot]` (199175422) and
`github-advanced-security[bot]` (62310815). The
select job and `publish-feedback` read the list from the resolved config; `fix-ci-context.mjs`
and `pr-dispatch-feedback.yml` read it from the base's `pr-pipeline.yaml`. Absent: none.

| Key | Default | Meaning |
|---|---|---|
| `reviewer-ids` | `[]` | Account ids of the extra review bots whose threads `address-feedback` works. |
| `lane-cleared.resolve` | `true` | Whether `resolve-feedback-threads` resolves a thread its own review lane cleared at the current head (Resolve, Cleared, above). `false` restores the stricter rule: a cleared line resolves nothing, and a CRITICAL or person-joined thread stays for the person. |
| `lane-cleared.never-clear` | `[token, secret, credential, password, private key, signing key, api key, ssh key, account, billing, cost, spend]` | Terms that keep a cleared thread open when any reviewer comment in it contains one, matched case-insensitively after any character that is not a letter or digit, so `GITHUB_TOKEN` matches `token`; a space in a term also matches `_` or `-`. A token or secret leak, an account compromise, billing or cost never auto-clears (owner direction: the security boundary is tokens, secrets, accounts and billing). Every other finding reason may clear. An empty list lets every reason clear. |
