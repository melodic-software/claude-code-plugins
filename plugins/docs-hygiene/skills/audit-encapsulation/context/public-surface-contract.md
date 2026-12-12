# Skill public-surface contract

The contract this skill audits against, for any repo with `.claude/skills/`. The bundled `scripts/detect.sh` encodes it mechanically; this file is the reasoning the agent applies when classifying and remediating hits. A consuming repo may layer its own conventions on top, but the surfaces and carve-outs below are what the detector implements.

Upstream anchors, cited by URL and not recapped. Anthropic publishes no formal public-surface contract for skills, so this is a stricter discipline consistent with the documented progressive-disclosure model. Verified 2026-09-06: the skill-authoring best-practices page below carries "Progressive disclosure patterns", "Anti-patterns to avoid", and "Token budgets", and defines no public-versus-private split among a skill's bundled files. Recheck when that page gains a section naming which files inside a skill directory are public, or when the skills specification defines one:

- <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#anti-patterns-to-avoid>
- <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#progressive-disclosure-patterns>
- <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#token-budgets>
- <https://agentskills.io/specification>

## Public surface

The public surface of a skill is only:

1. YAML frontmatter (the documented fields)
2. Documented actions: named action + arg shape + output shape declared in the SKILL.md body
3. Arguments and flags
4. The `/skill-name` slash invocation (`/plugin:skill-name` for plugin-packaged skills)

Rules, agents, other skills, prose docs, ADRs, READMEs, and CI configs are the external consumers. Each says what it wants in natural language (`/skill-name <action> <args>`); the skill body decides how: which scripts to call, which schemas to validate against, which reference files to load.

## Private: everything else

Anything inside `.claude/skills/<X>/` beyond the public surface is private: all files, all subdirectories regardless of name (`context/`, `reference/`, `actions/`, `evals/`, `templates/`, or any other author-chosen name), all `*.schema.json` files at any depth, and all heading anchors inside `SKILL.md` or its supporting files. Authors may rename, refactor, split, or merge any private surface without breaking external consumers, because no external consumer may depend on it.

This keeps skills rip-and-paste portable: moving `.claude/skills/<name>/` into another repo carries every implementation detail with it; nothing outside the skill depends on internal layout. Caveat: CI / hook / registry consumers of the entry surface (carve-out below) re-point on rip.

## Carve-out: `scripts/` entry surface

A skill's `scripts/` directory is its declared entry surface. Harness surfaces, CI workflows, git hooks, and automation registries outside `plugins/` may path-cite `scripts/` entry scripts directly. **Sibling skills may not**, because skill-to-skill stays slash-only. That outbound half is out of scope for this inbound audit; a consuming repo that wants it enforced wires its own outbound gate.

In a marketplace monorepo the carve-out narrows: a file under `plugins/<q>/` that path-cites another plugin's `scripts/` is a violation (plugins install independently, so the path can be absent; cite `/plugin:skill`). The same plugin's own files stay legal.

### Layered convention. Plugin monorepos where the plugin is the shipping unit

A consuming repo whose shipping unit is the plugin rather than the skill may treat intra-plugin
sibling-skill citation as legal, because the portability this contract protects is not at risk
between two skills that always ship together. The repo must actually be built that way: one manifest and one version per plugin,
no per-skill manifest, and no installation path that separates two skills in the same plugin.

The relaxation is intra-plugin only. Cross-plugin path citation stays a violation, since plugins
install independently and the cited path can be absent. That covers every spelling of the target:
the skill root (`plugins/<p>/skills/<s>`), a bare `SKILL.md`, any subdirectory, `scripts/`, a `../`
path, and a `github.com` tree/blob or `raw.githubusercontent.com` URL into the skills folder.
Heading anchors stay private in both cases, because a heading is body structure whatever ships
alongside it.

A marketplace repo also never names its own marketplace id (`<plugin>@<id>`) outside an install
recipe line: the id is a deployment detail of one install, so prose and config cite
`/plugin:skill` instead. Third-party ids are not covered.

Fixtures, evals and tests that exist to exercise a detector embed literal violations. The consuming
repo lists each in an allowlist of `path<TAB>reason` rows the detector reads
(`docs/conventions/audit-encapsulation-allowlist.tsv` by default, `--allowlist <file>` otherwise);
a real cite is fixed, never listed.

A repo that has not declared such a convention gets the unrelaxed contract above.

A skill may expose a `scripts/<name>.sh` entry as a declared public facade (delegating to a private backend directory) that hooks/CI invoke directly, instead of vendoring a copy of the logic. A meta-tooling consumer that only reads a skill-internal path as data, such as a version-drift gate reading a pinned-version file or a path-scoped trigger naming the file it watches, cites that path under the KIND-2 forced-cite exemption (see the filter taxonomy in SKILL.md). Logic invocation goes through the facade; data/path reference is KIND-2.

## Carve-out: data files at skill root

Plain data files at skill root (`<skill>/<name>.json` or a `<skill>/<name>.md` data table, not `*.schema.json`) are a documented exception to "everything inside is private": legal external cites. The data file is the canonical single source the skill reads at runtime, and a vendored copy would race the skill's writer. Schema files (`*.schema.json`) stay private. Route via `/skill-name <action>` or vendor the schema to a shared tooling location the consumer repo owns.

## Cite by slash invocation, never by path or heading anchor

External citations into skill internals fragment the contract: when skill authors refactor, every external citation breaks silently because nothing enforces the link.

| Violation shape | Fix |
|-----------------|-----|
| Cite to any path inside `.claude/skills/<X>/` from a rule / agent / doc / prose, other than the carve-outs above and a bare `<X>/SKILL.md` from outside `plugins/` or inside the same plugin (legal, discouraged) | Replace with `/skill-name <action>` natural-language invocation. The skill body chooses which internal file / script / schema to use. Add the action if missing |
| Cite to `.claude/skills/<X>/SKILL.md#some-heading` from outside | Heading anchors are body structure (private). Replace with `/skill-name <action>` invocation |
| Cite to `<skill>/<file>.schema.json` from outside | Replace with `/skill-name <action>` (the action validates internally). Schema location is implementation detail |
| Cite to `<skill>/<subdir>/<topic>.md` where the content is genuinely cross-cutting shared vocabulary or constraint | **Path A, promote.** Move the content to a shared rule or convention doc outside the skill (e.g. `.claude/rules/<topic>.md`); consumers cite the new location |
| Cite to `<skill>/<subdir>/<topic>.md` where the content belongs to the skill | **Path B, route.** Replace the external reference with a `/skill-name` invocation, or `/skill-name <action>` if a matching action exists |

When promoting (Path A), leave the original file in place if the skill still consumes it; the promoted doc becomes the single source of truth and the skill's internals reference it. Don't dual-maintain the same body in both locations.

## CI / git-hook consumption: entry surface, not internals

Workflows and git hooks needing logic that also lives in a skill consume the skill's `scripts/` entry surface directly per the entry-surface carve-out. The registry (workflow YAML, hook config) holds a pointer to the entry script or a thin protocol adapter delegating to it, never a reach into `lib/` or any other private subdirectory.

| Need | Technique |
|---|---|
| Skill logic from CI / hooks / automation registries | **Direct entry-surface consumption.** Path-cite the skill's `scripts/` entry script, or a thin protocol adapter delegating to it |
| A few lines, not worth an entry script | **Intentional duplication.** The skill has its version; the hook has its own. Audit alignment via a test; a comment names the duplicate |
| Mature, repo-external reuse | **Plugin packaging.** Graduate the skill to a plugin; the manifest declares interfaces |
| LLM-shaped CI work (not a mechanical gate) | **Headless invocation.** CI runs `claude -p '/skill <action>'`. Reserve for non-mechanical work |

The choice is per-cite. The bundled `scripts/detect.sh` is a candidate enumerator: exit 1 means candidates exist after mechanical filters, not adjudicated violations. Classify via the skill filter taxonomy before treating hits as illegal. Do not hard-gate CI or pre-commit on that exit code alone; a consuming repo that wants a gate must adjudicate (or maintain an explicit baseline) rather than wiring the raw enumerator exit.

## What this contract does not cover

- **Self-citation** inside a skill's own files (`.claude/skills/<X>/SKILL.md` citing `.claude/skills/<X>/context/<topic>.md`) is legal and expected: progressive disclosure depends on it.
- **Plugin-cache citations** (`~/.claude/plugins/cache/<plugin>/...`): upstream territory; treat by the upstream's contract, not this one.
- **Worktree citations**: worktrees share the same `.claude/skills/` tree as the main checkout; the same rules apply at the root path.
