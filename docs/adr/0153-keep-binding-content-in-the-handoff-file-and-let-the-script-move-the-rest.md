# Keep binding content in the handoff file and let the script move the rest

Resumed sessions read the handoff file, which must stay compact while keeping every binding rule.
The script fits it to the byte cap by moving only non-binding sections; if binding content alone
exceeds the cap, it writes the file and reports the overrun. Rules, preferences, goal amendments,
open questions, decisions, and reminders leave only when retired or promoted to an instruction file,
archived verbatim with reason. Because handoffs outlive the plugin version that wrote them, section
or order changes increment `handoff_shape`, older shapes stay readable, and released shape bugs are
fixed forward.

## Considered options

- **Writer fits the file:** earlier approach evicted 20 binding rules to pass the size check
  ([#13847](https://github.com/melodic-software/claude-code-plugins/issues/13847)).
- **Newest by count / keep everything / owner summaries / hand edits:** drops binding amendments,
  grows unbounded, blocks on owner, or loses replaced text.
- **Reorder under one shape / separate fit command:** breaks older validators or leaves an unfitted
  write path.

## Consequences

- Direction changes are non-binding and may be evicted.
- Role chains store standing rules, preferences, and decisions in a separate standing-rules file.
- Change the cap only on a passing resume eval.

## Confirmation

Verified by [`test_save_point.py`](../../plugins/session-flow/scripts/tests/test_save_point.py) and
[`test_handoff_chain.py`](../../plugins/session-flow/scripts/tests/test_handoff_chain.py).
