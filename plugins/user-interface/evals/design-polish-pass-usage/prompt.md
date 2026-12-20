---
schema_version: "1.1"
name: design-polish-pass-usage
description: "Happy path: a polish request on a screen that already works fixes what moves when a value or a state changes, and does not redesign the screen. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, layout-stability, polish, happy-path]
runs: 5
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "design gives the live request count equal-width digits, stops the current tab from changing width, and keeps the sections and controls the page has"
---

Use the user-interface:design skill. This usage page works, but it feels unfinished. Give it a polish pass. This run cannot write files, so put the revised component and CSS in your reply.

```jsx
export function UsagePage({ team, tab, onTab }) {
  const [used, setUsed] = useState(0);
  useEffect(() => subscribeToUsage(team.id, setUsed), [team.id]);

  return (
    <main className="usage">
      <h1>Usage</h1>
      <div className="tabs">
        {["Requests", "Storage", "Seats"].map((t) => (
          <button key={t} type="button" aria-pressed={t === tab} onClick={() => onTab(t)}>{t}</button>
        ))}
      </div>
      <p className="meter">
        <span className="count">{used.toLocaleString()}</span> of {team.limit.toLocaleString()} requests
        <a href="/billing">Raise limit</a>
      </p>
    </main>
  );
}
```

```css
.usage { max-width: 640px; margin: 0 auto; padding: 24px; }
.tabs { display: flex; gap: 8px; }
.tabs button { padding: 10px 12px; border: 0; background: none; font-weight: 400; }
.tabs button[aria-pressed="true"] { font-weight: 700; }
.count { font-size: 32px; }
```
