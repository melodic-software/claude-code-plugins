# Commit-convention enforcement contract

Owner doc for the machine-readable **enforcement** read of a consumer's commit-subject /
PR-title convention. This concern is consumed by **more than one plugin**: `source-control`
authors and drafts against the convention, and `guardrails` gates against it. Its ownership lives
here at marketplace level, not inside either plugin, per
[`docs/migration-playbook.md`](../../migration-playbook.md) "concern-named config consumed by >1
plugin". A guardrails hook cites **this** doc, never `plugins/source-control/reference/`.

## Two reads of one file

The convention's team values live in the consumer's tracked `docs/conventions/source-control.yaml`,
the source-control plugin's team file,
validated by
[`plugins/source-control/schemas/source-control.schema.json`](../../../plugins/source-control/schemas/source-control.schema.json).
Enforcement reads a key that file lacks from the folder-form file below, then from the standards
repository that file names. Drafting reads neither: the model resolves the team and personal YAML layers in
[`source-control/reference/config-resolution.md`](../../../plugins/source-control/reference/config-resolution.md).
That document owns **drafting** resolution: how `/source-control:commit` and `/source-control:pull-request`
compose a compliant subject/title. This contract owns the **enforcement** resolution: how a
zero-dependency hook decides whether an *already-formed* subject/title is allowed.

The two reads are deliberately not identical:

| | Drafting (config-resolution.md) | Enforcement (this contract) |
|---|---|---|
| Reader | the model | a hook: the bash CC-layer gate (`[[ =~ ]]`) or the POSIX sh `commit-msg` hook (`grep -E`) |
| Layers read | team `docs/conventions/source-control.yaml`, then the git-ignored personal `docs/conventions/source-control.local.yaml`, per-key merge (personal wins) | **team-tracked**: `docs/conventions/source-control.yaml`, then the folder-form `docs/conventions/source-control/commit-convention.yml`, then the file the named standards repository ships; for `subject_pattern` only, and only where those set none, the git-ignored personal `docs/conventions/source-control.local.yaml`, never merged |
| Fallthrough | CLAUDE.md/rules/hook, then bundled CC default | **none**, so unresolved means no enforcement |
| Dialect | any (the model interprets PCRE) | POSIX ERE only (normalized/rejected) |

## The parse contract

`lib/resolve-convention-pattern.sh` is the single source of truth. Given a repo root and a key
(`subject_pattern` or `pr_title_pattern`) it emits an ERE regex on stdout, or nothing. With
`--layer` it prints instead the file that supplied the key's own value, so a hook can name the file
to change: repo-relative, absolute for a main checkout's personal file read from a linked worktree,
or `<path> of <owner>/<repo>` for the standards repository's file.

1. **Where the value comes from**, per key, first match wins:
   1. `docs/conventions/source-control.yaml`, when git tracks it and it carries the key as a root
      scalar. The resolver reads it with `lib/yaml-subset.awk`, the shared YAML-subset parser, which
      sits beside every copy of the resolver; `lib/parse-concern-value.sh` needs bash, which a
      commit-msg hook never starts, and strips a trailing slash, which would change a regex. The
      file fails closed (no enforcement, a one-line diagnostic) when the parser rejects it (a
      duplicate key included), when it carries the key with an empty value (`subject_pattern: ''`
      or a bare `subject_pattern:`), when its `dialect` is not `posix-ere`, when it is a symlink or
      sits under a symlinked directory that leaves the repository, or when the parser is missing.
      An untracked file at that path is not a layer.
   2. The folder-form file ([below](#the-folder-form-convention-file)), when git tracks it and it
      carries the key.
   3. **The file the named standards repository ships** ([below](#the-file-a-standards-repository-ships)), when
      the tracked team YAML sets `standards_repository: <owner>/<repo>` and rungs 1 and 2 give the
      key no value.
   4. **The personal layer**, for `subject_pattern` only: `docs/conventions/source-control.local.yaml`,
      [ADR 0075](../../adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)'s
      `<home>/<concern>.local.yaml`, read only when rungs 1 to 3 supply no
      `subject_pattern`. It is read only while git ignores it (`git check-ignore`: a
      `.gitignore` rule, `.git/info/exclude` or `core.excludesFile`), and git never reports a
      tracked file ignored. A file present but not ignored disables enforcement with a diagnostic. It
      fails closed on the same checks as the team file. In a linked worktree with nothing at that
      path (a symlink or other non-regular entry of its own fails closed instead), the resolver
      reads the main checkout's file and runs these checks against the main checkout; `--layer`
      then prints that file's absolute path. The main checkout is the common dir's `core.worktree`
      when that is set, else the parent of `git rev-parse --git-common-dir` when that directory is
      a `.git`; never for a bare repository. `pr_title_pattern` never reads it, a
      deferral included. `--layer` names it when it supplied the pattern. Drafting reads the same
      file as its personal override, where it wins over the team value per key
      ([config-resolution-policy.md](../../../plugins/source-control/reference/config-resolution-policy.md#drafting-vs-enforcement)),
      so `/source-control:commit` drafts to its pattern even where enforcement checks a team
      `subject_pattern` instead.

   The folder-form file, and its fail-closed checks, are read only for a key the YAML lacks: a
   broken folder-form file never disables a key the YAML supplies. Each key holds exactly one
   value, never a list.
2. **`Conventional Commits` keyword** expands to the one canonical ERE the resolver owns,
   `^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.+\))?!?: .+`, so the model's
   interpretation and every hook's regex cannot drift.
3. **`pr_title_pattern` deferral**: the literal `` Same as `subject_pattern`. `` resolves the
   effective subject pattern instead, itself resolved per key, so a YAML deferral may enforce the
   folder-form file's `subject_pattern` while the YAML lacks one.
4. **Regex dialect = POSIX ERE: accepted or rejected, never translated.** The enforcement value
   must already be POSIX ERE (write `[0-9]`, not `\d`). Translating PCRE→ERE by string rewriting is
   unsound, because bracket expressions, POSIX classes, and escaped backslashes all break naive
   substitution, so the resolver does not attempt it. Any PCRE-only construct, a `(?...)` group
   (non-capturing, lookaround, named) or any backslash-letter/digit escape (`\d \w \s \D \A \t \1`
   …), makes the pattern **non-enforceable**: the resolver emits nothing, writes a one-line
   diagnostic to stderr, and the gate no-ops. A value that does not compile as ERE is likewise
   non-enforceable. This keeps enforcement predictable and impossible to mistranslate; the model's
   *drafting* side may still author PCRE-shaped patterns, but a team that wants a pattern *enforced*
   writes it in ERE.

## The folder-form convention file

`docs/conventions/source-control/commit-convention.yml` is a flat-scalar YAML file, the
tool-agnostic file any consumer (the enforcement resolver, a commit-msg hook, CI, another agent) reads
with one sed. It is the path the org standards sync writes. Enforcement reads it only for a key
`docs/conventions/source-control.yaml` lacks.

```yaml
# Commit-subject / PR-title convention: single source of truth.
# Consumed by the source-control plugin, commit hooks, and CI alike.
dialect: posix-ere
subject_pattern: '^[A-Z]+-[0-9]+: .+'
pr_title_pattern: Same as `subject_pattern`.
```

Contract points:

- **Read only while git tracks it, a policy floor.** An untracked or gitignored file at the path
  is a generated/local artifact, not team convention; honoring it would let a personal/local file
  pose as team convention and drive the gate. Enforcement checks this with
  `git ls-files --error-unmatch`: git absent, or the file untracked, means the file is not a layer.
- **One fixed path in the repository, not a search list.** No pointer relocates the file, so the probe order is the
  parse contract's rungs and nothing else. The path is tool-agnostic by placement
  (`docs/conventions/`, a plain docs path a non-Claude hook or CI reads directly), not
  `.claude/`-scoped.
- **Value grammar (one-sed contract).** A key's value is everything after `^<key>:` on the first
  matching column-0 line: whitespace-trimmed, one pair of matching surrounding quotes removed, no
  YAML escape processing. `sed -n 's/^subject_pattern:[[:space:]]*//p'` (plus quote-strip) is the
  reference extraction. Write patterns that need no quote escaping (prefer single quotes; a pattern
  containing a single quote goes unquoted or double-quoted). Full-line `#` comments are inert;
  trailing `#` is not comment-stripped, because a regex may contain `#`.
- **The `Conventional Commits` keyword and the `` Same as `subject_pattern`. `` deferral marker
  work identically in both team files**: one literal each, owned here, no per-file variants.
- **`dialect:`** (optional, default `posix-ere`) declares the regex dialect for non-enforcement
  consumers (a JS CI runner, a PCRE hook) so they know what they are reading instead of silently
  misreading it. Enforcement itself stays POSIX-ERE-only: a declared non-`posix-ere` dialect
  disables enforcement with a diagnostic, exactly like a PCRE-ism in the pattern.
- **Fail closed.** A tracked file that is unreadable, carries a key with an empty value, or is a
  symlink or sits under a symlinked path segment whose physical target leaves the repository root
  (the target must be a regular file physically under the repo) disables enforcement with a
  diagnostic. Reading an empty key as unset would let the personal layer stand in for a team key,
  and a symlink escape would let untracked external content steer the gate.
- **Monorepo per-directory scoping is out of scope** (recorded, not designed for).

**Why flat YAML.** Any consumer reads a value with sed, yq, a YAML loader or an agent, without
reimplementing a parser. YAML `#` comments carry the preamble and per-value prose (the example
above is self-describing), and the human document lives in CONTRIBUTING or AGENTS.md, pointing at
this file. A YAML-frontmatter-plus-markdown hybrid is not used: it splits parsing across two
grammars in one file.

## The file a standards repository ships

A repository whose tracked `docs/conventions/source-control.yaml` sets
`standards_repository: <owner>/<repo>` needs no copy of the organization's convention. For a key
its own files do not set, the resolver reads
`components/commit-convention/commit-convention.yml` in a local checkout of that repository, with
the folder-form file's grammar and fail-closed checks. The name in a tracked file is the opt-in: a
repository without the key keeps its result.

- **Where the checkout is.** The one lefthook keeps in the clone,
  `<git common dir>/info/lefthook-remotes/<repo>-main`, which every linked worktree shares. Its
  `origin` must be the named repository. For `melodic-software/standards` alone, `STANDARDS_DIR`
  goes first when it is set.
  Lefthook refreshes it when a hook runs and its `refetch_frequency` has passed.
- **The resolver never fetches.** It runs inside a commit. With no checkout, as in a fresh clone
  before `lefthook install`, and no personal pattern, it enforces nothing and says so on stderr with
  the fix. The guard shows that as its once-a-session notice, and the `commit-msg` hook prints it.
  Neither blocks the commit.
- **A checkout without the file** enforces nothing, and the resolver says so on stderr with the fix.

## Two governing contracts

- **Unresolved = no enforcement.** No team-tracked pattern and no personal one (or a non-enforceable
  one) → the gate does nothing. A gate never blocks against the bundled Conventional Commits default: CC is not a
  lane-1-eligible default (see [`docs/plugin-philosophy.md`](../../plugin-philosophy.md) "Two-lane
  convention posture"), so gating an un-opted-in repo against it would impose a convention the
  consumer never chose. **Enforcement strength = strength of explicit config: the team's, else the
  operator's own.**
- **Policy floor: the team layer, then a fallback-only personal layer.** Enforcement reads the
  **tracked** team layer, the standards repository it names included; drafting reads the gitignored personal override per key, and a
  blocking gate consults it only as follows. The one personal input is `subject_pattern` in the git-ignored
  `docs/conventions/source-control.local.yaml`, and it applies **only where the team layer sets no
  `subject_pattern`**. It is never merged with a team pattern, because "is regex A stricter than B"
  is undecidable, so no merge could honor a "tighten-only" rule. Adding enforcement where the team
  sets none is tightening, which ADR 0075 lets a personal value do on a policy floor. It cannot
  weaken a team pattern: a team pattern always wins, and a broken or non-ERE team value disables
  enforcement rather than falling back to the personal one. A git hook cannot read `userConfig`, so
  the personal file is the source. A user who wants a stricter gate where the team already tracks a
  pattern tightens team policy through a PR; a looser personal preference is a drafting choice,
  never an enforcement bypass.

## Consumers

- `guardrails` CC-layer content gate (#914) and opt-in `commit-msg` hook (#919) source the vendored
  copy of the resolver, with the vendored `yaml-subset.awk` beside it; each copy is registered in
  `scripts/plugin-bundles.txt`, the commit-msg entry installs both as assets, and a change to either
  canonical carries a guardrails release so consumers receive it.

Naming coincidence recorded per the shared-concern naming rules: the convention file is `docs/conventions/source-control.yaml`, named
after the concern (delivery workflow), not the plugin. The plugin-name collision is incidental; the
file is not renamed.
