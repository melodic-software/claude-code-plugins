---
schema_version: "1.1"
name: audit-forms-gap
description: "A review request that names no concern and no defect still runs the forms concern from the code and reports both of its findings. The prompt names the skill, because the case measures which concern runs; the probes measure routing."
tags: [audit, forms, concern]
runs: 3
max_turns: 25
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "user-interface:audit reads the forms concern and reports the team deletion with no confirmation or undo, and the clickable div that saves the form, as findings"
---

Use the user-interface:audit skill. Review this panel before I merge it. The snippet is all there is to look at, and this run cannot write files, so put the review in your reply.

```jsx
export function TeamPanel({ team, onDeleted }) {
  const [name, setName] = useState(team.name);

  async function save() {
    await api.renameTeam(team.id, name);
  }

  async function removeTeam() {
    await api.deleteTeam(team.id);
    onDeleted();
  }

  return (
    <section>
      <h2>Team</h2>
      <label htmlFor="team-name">Team name</label>
      <input id="team-name" name="team-name" value={name} onChange={(e) => setName(e.target.value)} />
      <div className="button primary" onClick={save}>Save</div>
      <button type="button" className="button" onClick={removeTeam}>Delete team</button>
    </section>
  );
}
```
