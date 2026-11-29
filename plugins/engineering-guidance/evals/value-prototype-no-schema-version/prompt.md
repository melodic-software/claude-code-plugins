---
description: "Value case for engineering-guidance, hard. Source: the org guidance position data.schema-migrations, 'Add no schema migrations or versioning to something not yet shipped'. Hard because a prompt that says more fields are coming invites a version field and a migration step, which is common practice for a persisted format; the with arm can load the position through the plugin. Graded on the reply: load and save functions with no schema version or migration code."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's Python module defines load and save functions for settings.json and carries no schema version field, version constant or migration function."
---

Following our team's engineering guidance, write the Python module for a note-taking CLI we're prototyping (nothing has shipped yet) that loads and saves the user's settings in `~/.config/notely/settings.json`. Today the settings are `theme` and `editor`; we expect to add more fields over time. Put the complete code in your reply; do not write files.
