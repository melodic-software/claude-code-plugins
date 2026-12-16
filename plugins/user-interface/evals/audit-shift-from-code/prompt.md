---
schema_version: "1.1"
name: audit-shift-from-code
description: "No-fire side of the rule that the live layout-shift check waits for a yes: the code shows the cause, so the finding comes now. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [audit, layout-stability, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "user-interface:audit reports the banner that mounts above the page after a fetch, and the image with no dimensions, as layout shifts read from the code, without waiting for a yes to run the app"
---

Use the user-interface:audit skill. Review this page for layout shift. The snippet is all there is to look at.

```jsx
export function Home() {
  const [notice, setNotice] = useState(null);
  useEffect(() => { fetch("/api/notice").then((r) => r.json()).then(setNotice); }, []);
  return (
    <>
      {notice && <div className="notice">{notice.text}</div>}
      <h1>Today</h1>
      <img src="/cover.jpg" alt="The office garden" />
      <p>Three things need your attention.</p>
    </>
  );
}
```
