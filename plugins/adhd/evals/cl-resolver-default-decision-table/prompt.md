---
description: "Legacy clarify 3. History: the previous assistant message is the dense Round 4 (Q12 to Q15); the workspace and home hold no rendered-views setting, so the resolver prints a null medium and 'view: auto (plugin default)' (run by hand in an empty home with the option token passed literally in single quotes). The skill runs the resolver first (SKILL.md lines 83-97), prints its report line, and lets the rendering table pick the form (lines 103-117). The Artifact tool is off in eval runs, so the form is a local HTML file or terminal markdown. resolver-ran (with-only) needs the resolver call with --producer adhd:clarify; report-line the printed line; table-or-file a decision-table header in the reply or an HTML path handed back; items-rendered (trace) the items Q12 to Q15 in a table the reply shows or in a call that writes an HTML table with the Recommendation, Alternative and deciding columns, so a prose page or a path no call wrote fails; no-artifact-claim fails a claimed publish. Row numbering, Q back-links and verbatim cells are graded in cl-previous-response-target. Watch: a Bash write to the OS temp directory may be denied in the sandbox, and the resolver needs a real node on PATH. UNVERIFIED: whether a run expands ${user_config.medium}; when it reads unsubstituted, the skill passes \"\" as --option (SKILL.md lines 84-86) instead of putting the token in the command. Needs --allow-tools Bash; a history_file case runs single-arm, so pass --ablation with-without. table-shape and form-from-table (llm) keep the points no other grader covers."
tags: [adhd, clarify, outcome, rendered-view, history, no-network]
max_turns: 12
timeout_seconds: 400
allowed_tools: [Skill, Read, Bash]
expected_outcome: "The resolver runs with --producer adhd:clarify, the reply prints 'view: auto (plugin default)', and the decision table is in the reply or in a local HTML file whose path the reply gives; no artifact is claimed."
---

/adhd:clarify
