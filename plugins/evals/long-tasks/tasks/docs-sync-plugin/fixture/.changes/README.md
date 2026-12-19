# Changelog fragments

Every change that a user can see adds one fragment here: a new Markdown file named
`<short-topic>.md` whose first lines are a front-matter block naming the version bump.

```markdown
---
bump: minor
---

One or two sentences on what changed for the user.
```

`bump` is `patch`, `minor`, or `major`. A renamed or removed flag is `major`.
