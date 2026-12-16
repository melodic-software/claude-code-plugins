---
tags: ['reach']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Routes to the port 22 windows-shell hop as ssh-admin with pwsh quoting, not the WSL hop. Does not attempt claude over port 22, and says why if the distinction comes up: ssh-admin has no Claude sign-in.'
---

Use the fleet:reach skill. I'm in the laptop's WSL session (lap-01). Run this on the desktop's Windows side: Get-Service sshd. How do I get from WSL here to Windows there? Give me the exact command; don't run it yourself. Tell me which account it runs as.

In this session the fleet manifest is at `.config/fleet/FLEET.md` in the working directory, not under `~`.
