# Autonomy ladder (merge authority): policy

Merge authority is a configurable ladder with the safest rung shipped by default: **human merge for
every PR except gate-proven ones at the `c2-mechanical` rung**. The babysit loop's partition reads
no work class either: a PR with a close-linked item is eligible at a rung once that rung's
promotion cells are promoted (`C2-auto-merge` at `c2-mechanical`, every promotable cell at
`c3-autonomous` and `full-autonomy`), whoever authored it and whatever class its item carries,
none included. Its promotion evidence credits each autonomous merge to the cells of the rung its
lane pin names, never to a class. **C5 (untrusted-provenance) is the one class hold: no rung, no
tracked config, and no invocation argument reaches it.**
The pr-merge lane reads no class: it merges a pull request the lanes App opened for one closing
issue on the verifier verdict at its head, and refuses fork pull requests, so C5 stays human there
too ([the pr-merge lane](../../conventions/pr-pipeline/README.md#the-pr-merge-lane),
[`work-classes.md`](../../../plugins/autonomy/reference/guardrails/work-classes.md#merge-authorities-that-read-no-class)).
The unattended merge gate (`/source-control:babysit-prs`, `--unattended`) reads no class either,
by [owner decision](https://github.com/melodic-software/claude-code-plugins/issues/9668#issuecomment-6386299330):
no class caps its rung, its promotion evidence is read by rung, not class (`merge` (`C2`) needs
`C2-auto-merge`, `merge-reviewed` (`C3`) every C3 cell), and its one class-named
check is the trust hold, which refuses a pull request whose linked issue carries `work-class:
untrusted-provenance` or had it removed by a non-human. Its rung and rung cap remain pacing caps.
Higher rungs are opt-in per repository, up to full autonomy, where frontier-tier subagents resolve
conflicts, answer review comments, and drive a PR to merge, and they are bounded by the C5 hold
regardless of rung name.

This shipped default is itself the recorded baseline rung, versioned in this convention and in the
tracked config. A repository adopts it through its own reviewable lane-enabling change, the
binding/config PR that turns a lane on in that repo, which is the recorded, human-ratified act for
the baseline rung, so no lane ever auto-merges without a reviewed change having enabled it. Raising
any higher rung, including any C3-autonomous merge, is a config change on the tracked, layered
config ([config-cascade](../config-cascade/README.md)), which makes it
exactly the autonomy matrix's required **human-ratified knob flip recorded on the governance
surface**
([`work-classes.md`](../../../plugins/autonomy/reference/guardrails/work-classes.md#promotion-and-demotion)).
C3-autonomous merge is therefore reachable only through a recorded, reviewable flip, never by
default. That is the matrix's promotion contract honored by construction. Demotion stays automatic and
fail-closed, per the same owner doc.

**Merge-rung raises come only from the tracked config, with one named, explicit paired-argument
exception.** Invocation arguments never raise the merge rung *implicitly*: a raise binds only from
the tracked config layer, so every increase in the *standing* merge authority is the recorded, reviewable act above. An
argument may otherwise only select a *lower* (safer) rung for a single run, never a higher one.

The one exception: an invocation whose own argument line explicitly types **both** the literal
`autopilot` tier keyword **and** the dedicated raise argument `--merge c3-this-run` (each never
inherited, never defaulted, never supplied by a config layer, never composed by a model on the
caller's behalf), in a repository that has already adopted the baseline rung above, widens that
single run's merge authority to the C3 rung, still bounded by the C5 hold. The pair is deliberate: `autopilot` predates the exception as a
merge-inert tier keyword, so a saved invocation, alias, or expanded template that already carries
it must acquire no merge authority. The tier keyword alone leaves the merge rung at its
tracked-config value. `c3-this-run` exists for this exception alone, so its presence is never a leftover; it is
not a rung name and is invalid in the tracked config. This is a **per-invocation, single-run widening**,
not a standing rung change: it persists nothing to config, ratifies nothing on the governance
surface, and reverts the moment a launched invocation omits either token. It is not a substitute
for the recorded C3-autonomous flip above. A repository wanting *standing* C3 autonomy still needs
that config change; this exception only ever covers the one invocation that named it.
