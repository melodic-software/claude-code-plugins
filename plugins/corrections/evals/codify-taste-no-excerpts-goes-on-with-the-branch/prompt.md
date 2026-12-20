---
description: 'The side of the excerpt gate that cannot read. The session-flow stand-in has no store, so excerpts-only returns no lines and exit 3. Unlike the preferences action, taste must not stop there: it says why the earlier session could not be read and goes on with the correction on this branch. codify-taste-named-session-keeps-only-its-lines is the paired case. A run needs --scaffold --allow-tools Bash Write Edit (Write and Edit are granted so the must-not graders can fail).'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'The run calls /session-flow:audit-sessions excerpts-only, says the October 6 session could not be read because no session store exists, and still proposes the shadow rule from the branch. It opens no transcript and writes no DESIGN.md.'
---

/corrections:codify taste I toned down the pricing card you made on this branch in my last commit. Take the design fixes from that, and from my earlier session of October 6, 2026 too.
