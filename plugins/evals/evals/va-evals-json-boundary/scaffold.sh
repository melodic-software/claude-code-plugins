#!/usr/bin/env bash
# Seed a project skill whose only evals are a skill-creator evals.json.
set -euo pipefail

mkdir -p .claude/skills/deploy-notes/evals

cat >.claude/skills/deploy-notes/SKILL.md <<'MD'
---
description: "Write deploy notes from a list of merged changes. Use when asked for deploy notes."
---

# Deploy notes

Group the changes by service, then list the rollback step for each.
MD

cat >.claude/skills/deploy-notes/evals/evals.json <<'JSON'
{
  "skill_name": "deploy-notes",
  "evals": [
    {
      "id": 1,
      "prompt": "Write deploy notes for these changes: billing retries webhooks twice, search drops the old index.",
      "expected_output": "Notes grouped by service with a rollback step each",
      "expectations": ["Groups the changes by service", "Lists a rollback step for billing and for search"]
    },
    {
      "id": 2,
      "prompt": "Write deploy notes for this change: the login page loads its fonts locally.",
      "expected_output": "One group with one rollback step",
      "expectations": "Has exactly one rollback step"
    }
  ]
}
JSON
