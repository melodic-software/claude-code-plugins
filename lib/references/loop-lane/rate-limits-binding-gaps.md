# Rate-limits binding: unattributable cases

**Known gap: unattributable cases.** The gap narrows rather than closes. A switch the lane cannot
attribute goes unseen: the snapshot's field is absent whenever the writer could not attribute, a reader
that cannot read `.oauthAccount.emailAddress` keeps its latch (fail-closed, never a spurious drop)
until the latched pause ends, and a pause whose tripping snapshot has no `account.email` starts with
no latched account and adopts the first account it reads, so a switch before that read goes unseen.
All three depend on an internal `.claude.json` key or on the writer's attribution.

**Guard-mode telemetry.** Each lane records the guard's mode, proactive, reactive, or unknown, in
its #502 telemetry block every cycle, so a silent degradation to reactive-only stays visible in
that block.
