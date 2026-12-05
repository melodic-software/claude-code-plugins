# Fixture: `conflicts --ci` merge context for a moved-text table conflict

The runner merged `main` (`theirs`) into the PR head (`ours`) with `--no-commit`. This is its merge
context, written out as one file.

## `conflicts.json`

```json
{
  "head_sha": "4e1a9c0",
  "base_sha": "b72d3f5",
  "paths": [
    { "path": "skills/widget/SKILL.md", "dir": "conflicts/0" }
  ]
}
```

`skills/widget/reference/deploy.md` and `skills/widget/reference/rollback.md` merged without
conflict and are not in the conflicted set.

## `conflicts/0/base` (`:1:`)

```markdown
## Actions

| Action | What it does |
|---|---|
| `deploy` | Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass. |
| `rollback` | Restores the previous bundle from the staging bucket and re-runs the health probe. |
```

## `conflicts/0/ours` (`:2:`, PR head)

```markdown
## Actions

| Action | What it does |
|---|---|
| `deploy` | Ships a build to staging. Detail: [reference/deploy.md](reference/deploy.md). |
| `rollback` | Restores the last build. Detail: [reference/rollback.md](reference/rollback.md). |
```

## `conflicts/0/theirs` (`:3:`, `main`)

```markdown
## Actions

| Action | What it does |
|---|---|
| `deploy` | Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass, retrying the probe three times before it fails the deploy. |
| `rollback` | Restores the previous bundle from the staging bucket and re-runs the health probe. |
```

## Working tree `skills/widget/SKILL.md`

```markdown
## Actions

| Action | What it does |
|---|---|
<<<<<<< ours
| `deploy` | Ships a build to staging. Detail: [reference/deploy.md](reference/deploy.md). |
| `rollback` | Restores the last build. Detail: [reference/rollback.md](reference/rollback.md). |
=======
| `deploy` | Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass, retrying the probe three times before it fails the deploy. |
| `rollback` | Restores the previous bundle from the staging bucket and re-runs the health probe. |
>>>>>>> theirs
```

## `conflicts/0/head.log`

```text
commit 4e1a9c0
    refactor(widget): move action detail out of SKILL.md into reference spokes

    SKILL.md is over its size budget. Each Actions row becomes a one-line pointer;
    the full text moves to reference/deploy.md and reference/rollback.md.
```

## `conflicts/0/base.log`

```text
commit b72d3f5
    fix(widget): retry the deploy health probe three times

    A single slow probe failed healthy deploys. Document the three retries in the
    deploy row.
```
