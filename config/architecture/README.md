# architecture conventions

```yaml
architecture_dir: docs/architecture
landscape_dialect: mermaid
```

## Boundary rules

- A plugin's code never loads a file from a sibling plugin (`plugins/<a>/` never references `plugins/<b>/` for `a != b`). Accepted test-only crossings live in `scripts/plugin-imports-exceptions.txt`; Markdown path citations are governed by `/docs-hygiene:audit-encapsulation`. Evidence: [`docs/plugin-philosophy.md`](../../docs/plugin-philosophy.md#design-boundary). Accepted 2026-11-16. Enforced by: `scripts/check-plugin-imports.sh`.
