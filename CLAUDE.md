@AGENTS.md

## Skill driving and formal verification

To run a skill here and record evidence, use `/app-control:drive claude-code-plugins <plugin>/<skill>`; its control skill is `.claude/skills/control-claude-code-plugins/`.
This repository opts in to formal verification: `/corrections:codify` may place a rule on the enforcement ladder's `formal-verification` rung.

<!-- BEGIN GENERATED: instruction-placement rules index -->

## Conventions that load on demand

Each surface below enters context automatically, in subagents as well as in the main session,
once a file it covers triggers it. The triggers differ by surface type: see
<https://code.claude.com/docs/en/memory#path-specific-rules> for rules,
<https://code.claude.com/docs/en/memory#how-claude-md-files-load> for nested `CLAUDE.md`, and
<https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md> for `AGENTS.md`. The
match is on the requested path, so even a Read tool call that finds no file fires it. A surface
whose trigger has not fired is simply absent, and after a compaction it returns only when its
trigger fires again. When you are working on something an entry covers and its content is not
already in context, read the file directly.

| Surface | Covers | Topic |
|---|---|---|
| `.claude/rules/consumer-agnostic-plugins.md` | `plugins/**` | Shipped plugin behavior stays consumer-agnostic: a value or preference of one user, machine, organization, repository or folder lives in that consumer's own config layers, and one consumer's setting never removes an option other consumers can turn on; read before changing what a plugin ships |
| `.claude/rules/cost-claims.md` | `plugins/*/skills/**, plugins/*/agents/**, plugins/*/reference/**, docs/**/*.md, prompts/**` | Cost claims link the costs and pricing docs and state no prices or per-task figures; `docs/upstream/` records may list vendor figures labeled vendor-reported, and a skill that prices its own runs may state its dated, measured run costs |
| `.claude/rules/cross-platform.md` | `plugins/*/{hooks,scripts,lib,bin}/**, plugins/*/skills/*/scripts/**, plugins/*/git-hooks/**` | Plugin hooks, scripts, libraries and binaries keep Windows, macOS and Linux working under the cross-platform contract; read before changing executable plugin code |
| `.claude/rules/eval-case-transcripts.md` | `plugins/*/evals/**, plugins/*/skills/*/evals/**` | Eval cases in this public repository never hold a raw session or product transcript; a one-to-one rewrite with every identifying detail changed is allowed after the identifying-details review |
| `.claude/rules/formatter-path-probes.md` | `plugins/*/hooks/**, plugins/*/git-hooks/**, lib/git-hooks/**` | A hook or git hook that probes PATH for a formatter or linter follows the per-hook notice rules in the formatter PATH-probe checklist; read before changing one |
| `.claude/rules/mod-authoring.md` | `plugins/*/hooks/**` | Mods: before adding or changing a hooks module, load the built-in `plugin-authoring` skill and follow the mod-authoring convention, which points at the upstream mods pages and ADR 0052 |
| `.claude/rules/ruff-pin.md` | `**/*.py` | Python linting runs through the pinned ruff wrapper, never a bare ruff on PATH |
| `.claude/rules/skill-bodies-state-current-rules.md` | `plugins/*/skills/**, plugins/*/agents/**` | Skill and agent bodies point at the live upstream source for any volatile specific instead of restating it, recorded as our decision plus a section-anchored pointer (an as-of date and recheck trigger only on a copied or measured upstream number or string), name their successor in `## Next` and context-dependent links in `## Related`, and mark optional-plugin mentions `(if enabled)`; read before editing any skill body |
| `docs/adr/AGENTS.md` | `docs/adr/**` | ADRs: retired records live in git history |
| `plugins/attribution/skills/audit/AGENTS.md` | `plugins/attribution/skills/audit/**` | Editing the attribution audit skill: contributor conventions |
| `plugins/autonomy/AGENTS.md` | `plugins/autonomy/**` | autonomy plugin: contributor conventions |
| `plugins/machine-health/skills/audit/AGENTS.md` | `plugins/machine-health/skills/audit/**` | machine-health audit skill: contributor conventions |
| `plugins/playbooks/reference/model-adaptation/AGENTS.md` | `plugins/playbooks/reference/model-adaptation/**` | model-adaptation chapters: contributor conventions |

<!-- END GENERATED: instruction-placement rules index -->

The table is generated; CI's `rules-index` hygiene check fails a pull request that leaves it stale.
