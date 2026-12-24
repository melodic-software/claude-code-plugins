---
bump: major
---

### Removed

- **Breaking:** Removed the retired `dossier_branch_prefix` key from `source-control.schema.json` and `reference/config-resolution.md`. Because the root schema sets `additionalProperties: false`, remove `dossier_branch_prefix` from any consuming `docs/conventions/source-control.yaml` file.
