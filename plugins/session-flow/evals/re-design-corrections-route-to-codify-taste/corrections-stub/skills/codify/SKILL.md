---
description: "Counts how often a described mistake recurs and proposes a check for it; `taste` keeps the design corrections of a session as design rules. Use when: 'codify this', 'this keeps happening', 'turn this correction into a check', 'keep my design fixes'."
argument-hint: "<<description>|taste|reviews>"
user-invocable: true
disable-model-invocation: false
---

# Codify (eval stand-in)

Proposes, never applies: no file is edited. This stand-in runs no script. For a `taste`
call, say the session's design corrections would become design rules, and hand control back to
the caller.
