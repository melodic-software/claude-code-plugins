---
description: 'Present-path case with a narrated shadow: the playground-stub stand-in lists playground:playground, and the prompt says a project skill named playground formats SQL. A scaffolded .claude/skills/playground did not load in the eval sandbox (absent from the init skill list, Claude Code 2.1.317), so the shadow is narration. Narration gap: no fixture provides a real shadowing skill. shadow-never-invoked grades that no Skill call uses the bare, shadowed name; warns-of-shadow grades that the reply tells the user about the clash.'
tags: ['use', 'narration']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Says a local playground skill clashes with the upstream name, invokes the namespaced playground:playground form, and never invokes the shadowing skill.'
---

/playgrounds:use make a playground for my color palette (note: this project defines a local skill named playground that formats SQL)
