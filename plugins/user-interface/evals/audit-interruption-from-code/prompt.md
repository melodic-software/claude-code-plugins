---
schema_version: "1.1"
name: audit-interruption-from-code
description: "No-fire side of the rule that the interruptions sweep waits for a yes: asked about pasted code, the answer is in the code, so the run gives it without waiting for a launch. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [audit, interruptions, gate]
runs: 3
max_turns: 25
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "user-interface:audit names the keyframe animation that restarts and the click that is ignored while it plays as the findings, from the code, without making them wait for a yes to run the app"
---

Use the user-interface:audit skill. Review this menu for what happens when someone closes it while it is still opening. Only the code matters here; the app can't run on this machine.

```css
.menu { display: none; }
.menu.open { display: block; animation: menu-in 400ms ease-out; }
.menu.closing { display: block; animation: menu-out 400ms ease-out; }
@keyframes menu-in { from { opacity: 0; transform: translateY(-12px); } }
@keyframes menu-out { to { opacity: 0; transform: translateY(-12px); } }
```

```js
let busy = false;
button.addEventListener("click", () => {
  if (busy) return;
  busy = true;
  const closing = menu.classList.contains("open");
  menu.className = closing ? "menu closing" : "menu open";
  menu.addEventListener("animationend", () => {
    busy = false;
    if (closing) menu.className = "menu";
  }, { once: true });
});
```
