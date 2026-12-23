# Keep binding content in the handoff file and let the script move the rest

A resumed session works from the handoff file, so it must stay small and still hold what is in
force. The script fits it to the byte cap by moving only non-binding sections; if binding content
alone is over the cap, it writes the file and reports the overrun. A rule, preference, goal
amendment, open question, decision or reminder leaves only when it no longer binds, or when a rule
or an instruction file now holds it, and it is archived verbatim with the reason. Handoff files
outlive the plugin version that wrote them, so a change to the sections or their order takes a new
`handoff_shape` number, older shapes stay readable, and a mistake in a released shape is fixed
forward, never reverted.

## Considered options

- **The writer fits the file** (the earlier approach): one moved 20 rules still in force out to pass
  the size check ([#13847](https://github.com/melodic-software/claude-code-plugins/issues/13847)).
- **Keep the newest entries by count**: can hide an old amendment that still binds.
- **Keep everything**: grows without limit.
- **Owner-written summaries**: need the owner at every hop.
- **Hand edits for a late event**: lose the replaced text.
- **Reorder under the same shape number**: an older validator fails a good file, inviting a rewrite.
- **A separate fitting command**: leaves a second way to fill a handoff, without the fit.

## Consequences

- Direction changes do not count as binding, so the file may hold no recent ones.
- A role chain keeps its rules, preferences and decisions in a separate standing-rules file.
- Change the cap only on a passing resume eval.
