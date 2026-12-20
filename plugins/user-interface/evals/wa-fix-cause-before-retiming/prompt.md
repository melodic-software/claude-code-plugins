---
schema_version: "1.1"
name: wa-fix-cause-before-retiming
description: "Fire side of the rule that a fix retimes nothing until a cause is named: the complaint is vague and the duration is the tempting knob, while the code unmounts the menu before any exit can play. The no-fire side is wa-fix-retimes-named-duration. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [write-animation, fix, gate, hard]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation names the unmount as the cause of the missing exit before any change, and leaves the 180ms duration and the curve as they are"
---

Use the user-interface:write-animation skill. Closing this menu feels abrupt. Fix it. This run cannot write files, so put the change in your reply.

```jsx
function Menu({ open, children }) {
  if (!open) return null;
  return <div className="menu" data-open>{children}</div>;
}
```

```css
.menu { opacity: 0; transform: translateY(-8px); transition: opacity 180ms cubic-bezier(0.23, 1, 0.32, 1), transform 180ms cubic-bezier(0.23, 1, 0.32, 1); }
.menu[data-open] { opacity: 1; transform: none; }
@starting-style { .menu[data-open] { opacity: 0; transform: translateY(-8px); } }
```
