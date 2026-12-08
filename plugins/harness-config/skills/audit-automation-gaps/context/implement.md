# audit-automation-gaps: Phase 4, implement

Recover the prior run's verdicts first, rather than re-deriving them:

```bash
bash "<plugin-root>/skills/audit-automation-gaps/scripts/findings-state.sh" read \
  --plugin-data "<plugin-data>" --root <audited-repo-root>
```

That serves this project's newest run, a light run included. Never implement or offer a candidate
whose verdict is `unverified`: when the newest run holds only those, take an earlier verified run's
id from `list` and read it with `--run-id`, or re-run the audit if `read-verification.sh` (2.3) now
resolves `standard` or `strict`. Under `light` or `off` a re-run lists `unverified` again; say that
a verified run needs the level step 2.3 reads set to `standard` or `strict`. Implement the candidates
whose `approved` is `true`. Where
no candidate carries `approved: true`, the stored run predates the human's selection, so ask which
items to implement rather than treating every passing candidate as chosen: a `PASS` verdict is this
skill's judgment, not the operator's consent.

Exit 4 means this project has no stored run, which is the cue to audit first rather than to
implement from memory; the script never falls back to another project's artifact. Exit 5 is the different answer: stored state exists but cannot be trusted,
because a file is unreadable or a previous write half landed. Treat 5 as a state to repair or
re-audit, never as an absence, and say which of the two you got. `list` shows the earlier runs when
a specific one is wanted.

For each user-selected item:

1. **Explore**: re-read current state (may have changed since evaluation)
2. **Research + Validate**: verify the implementation approach against current docs. The audit
   already ran one batched fetch for Claude Code surfaces in Phase 2.2, so re-fetch only what the
   stored evidence does not already settle, or what has plausibly moved since the run was written.
   For a mod, load the built-in `plugin-authoring` skill before planning: its type declarations
   are the authority for the running build, and they win where a docs page disagrees
3. **Plan**: detailed implementation steps
4. **Implement**: execute with incremental validation and commit checkpoints; make settings-file
   edits through `update-config` per SKILL.md "Boundary, the bundled `update-config` skill"
5. **Test**: verify the automation works (run hooks, test skills, etc.)
6. **Review**: dispatch a fresh-context reviewer to check the change against existing patterns,
   since the context that wrote it is a biased judge of it. It lists only problems that should
   block the change, each with file and line, why it is wrong, and how to show it fails. Where no subagent surface exists,
   review inline and record that the review was same-context. Under a `light` or `off`
   verification level (2.3), dispatch no reviewer and review nothing inline: write
   `verification: skipped (<level>)` in the review's place
7. **Verify**: build/test the repo if code changed, confirm no regressions

Route steps 2-7 through the consuming environment's own workflow skills when it has them; the inline
steps stand on their own otherwise.
