---
description: "Create a git commit with resolved subject convention, Co-authored-by trailer, and surgical staging (no git add -A). Prefer bundled commit/commit-push-pr if it resolves in this session only for generic or one-shot PR commits. Use when: 'commit this', 'make a commit', 'commit with message HINT'. Not for push or PRs: /source-control:pull-request."
argument-hint: "[message-hint]"
user-invocable: true
disable-model-invocation: false
shell: bash
metadata:
  workflow-stage: implement
  summary: Commit with the resolved convention and surgical staging
---

# Commit

## Pre-computed context

Exec-bit backstop: !`bash "${CLAUDE_PLUGIN_ROOT}/skills/commit/scripts/exec-bit-check.sh" --probe 2>/dev/null || echo "unavailable — run the check manually"`

## Repository context. Probe the config layers

Classify config root first via `bash "${CLAUDE_PLUGIN_ROOT}/lib/config-root.sh" classify` (for `home`/`non-repo`, report team/personal layers N/A and skip repo probes; [config-resolution-policy.md](../../reference/config-resolution-policy.md)).

Read team keys (`subject_pattern`, `type_list`, `trailer_policy`) from tracked `docs/conventions/source-control.yaml` via `bash "${CLAUDE_PLUGIN_ROOT}/lib/convention-key.sh" layer "<repo-root>" <key>` (`value`/`list`), overridden per key by `docs/conventions/source-control.local.yaml` (`local-value`/`local-list`). Retired `.claude/source-control*.md` files are not read. Report supplying layer per value.

Run the 3 repo-scoped probes as separate calls using quoted repo-root magic pathspec `:/` (omit `--exclude-standard` on probes 2–3; keep out of `## Pre-computed context`; rationale: [reference/config-probes.md](reference/config-probes.md)):

1. Team trackedness: `git ls-files --error-unmatch -- ":/docs/conventions/source-control.yaml"`
2. Team existence (only if probe 1 nonzero): `git ls-files --cached --others -- ":/docs/conventions/source-control.yaml"`
3. Personal override existence: `git ls-files --cached --others -- ":/docs/conventions/source-control.local.yaml"`

| Probe 1 (tracked) | Probe 2 (exists) | Team-layer state |
| --- | --- | --- |
| exit 0 | not consulted | `present (tracked)` (active config layer) |
| nonzero | non-empty | `present but UNTRACKED` (deliberately **not** a config layer; never fold into "unknown") |
| nonzero | empty | `absent` |

## Per-commit checklist

Run **for every commit** in a session (commands, not memory):

1. **Resolve** subject convention + `trailer_policy` across layers.
2. **Stage** surgically by explicit path after checking the 4 preconditions below.
3. **Format** scoped to this commit's paths, re-staging fixes ([reference/format-check.md](reference/format-check.md)).
4. **Exec-bit** (`exec-bit-check.sh --fix -- <paths>`) **after** step 3.
5. **Pre-check** drafted subject against resolved pattern.
6. **Fragments** (for fragment-mode repos per [reference/changelog-fragments.md](reference/changelog-fragments.md)): pipe message to `write-changelog-fragments.sh` and stage printed paths.
7. **Commit** via Bash tool (`git commit -F - --cleanup=verbatim` with single-quoted heredoc + `--trailer` per `trailer_policy`).
8. **Report** resulting SHA + subject.

## Purpose

Canonical commit mechanic enforcing subject conventions, accurate `Co-authored-by:` trailers, and surgical staging without PowerShell here-string errors, `.git/<TEMP>.txt` pollution, flattened `-m` newlines, or `git add -A`/`.`.

## Subject convention ladder

Resolve in order:

1. **Layered source-control config** (`docs/conventions/source-control.yaml` + `.local.yaml`; [config-resolution.md](../../reference/config-resolution.md)). Expand literal `Conventional Commits` to the pattern below; use custom anchored regex as-is.
2. **Project docs/rules/commit-msg hook** when effective config leaves `subject_pattern` unset.
3. **Default Conventional Commits (11 types:** `build, chore, ci, docs, feat, fix, perf, refactor, revert, style, test`; never `security`; [reference/design-rationale.md](reference/design-rationale.md)):

```text
^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.+\))?!?: .+
```

Examples: `feat(auth): add OAuth login flow`, `fix(api): handle null user in /me endpoint`, `docs: clarify rebase guidance`, `refactor(skills)!: rename /simplify to /code-review`. Point to `/source-control:setup` when unconfigured and uninferable.

## Task

1. Survey working tree (`git status`, `git diff --cached --stat`).
2. Before `git add <path>...`, check each path against 4 silent-overwrite preconditions ([reference/staging-preconditions.md](reference/staging-preconditions.md)):
   - **Staged deletion** (`git diff --cached --name-status -- <path>` = `D`): skip path.
   - **Staged rename old side** (`R<score> <old> <new>`): skip `<old>`.
   - **Untracked files under directory** (`git status --porcelain -- <path>` shows `??`): stop and enumerate explicit files.
   - **Partial-staging split** (both `git diff --cached --stat -- <path>` and `git diff --stat -- <path>` non-empty): leave as-is.
3. Run [format-check.md](reference/format-check.md) scoped to this commit's paths and re-stage fixes.
4. Run exec-bit check **after** step 3 (pathspec required; exit 2 if omitted; pass `--all` only for deliberate whole-index sweep; [reference/exec-bit.md](reference/exec-bit.md)):

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/skills/commit/scripts/exec-bit-check.sh" --fix -- <path>...
   ```

5. Draft subject + optional body scoped to the staged diff.
6. Pre-check the drafted subject against the resolved pattern (on mismatch, show convention + examples and ask).
7. For fragment-mode repos ([reference/changelog-fragments.md](reference/changelog-fragments.md)), pipe drafted message from repo root and `git add` printed paths (on exit 2, rerun with `--level major|minor|patch|none`):

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/write-changelog-fragments.sh" <<'EOF'
   <the drafted message>
   EOF
   ```

8. Commit via Bash tool heredoc (`git commit -F - --cleanup=verbatim`), adding `--trailer` only when `trailer_policy` calls for one.
9. Report commit SHA + subject.

## Canonical bash form

```bash
# Omit --trailer when trailer_policy is "none"; substitute custom template if configured
git commit -F - --cleanup=verbatim \
  --trailer "<Co-authored-by trailer, placeholders filled>" \
  <<'EOF'
<subject shaped to satisfy the active subject convention>

<body wrapped at ~72 cols>
EOF
```

Hard rules: Bash tool only (never PowerShell `@'...'@`); single-quoted `<<'EOF'`; `--cleanup=verbatim`; never write messages inside `.git/` (use `mktemp` if a file is unavoidable). Dirty shared index pathspec `--only` form lives in [reference/pathspec-commits.md](reference/pathspec-commits.md). **Windows `core.filemode=false` caveat:** pathspec `--only` drops `100755` exec bits back to `100644`; commit newly-added shebang files with the **plain index form** and confirm via `git ls-tree HEAD -- <path>`.

## Pre-check

Regex-match drafted subject before `git commit`; on mismatch, surface convention name + examples and ask (shape-only fast-fail; project `commit-msg` hook remains authoritative).

## Trailer resolution

Default template: `Co-authored-by: Claude <model> <noreply@anthropic.com>` (optional context clause like `(1M context)` only when known and distinguishing). Fill `<model>` from running session knowledge (if uncertain, ask the person to check `/status`; never guess; [commands](https://code.claude.com/docs/en/commands#all-commands), [skill access](https://code.claude.com/docs/en/skills#restrict-claude%E2%80%99s-skill-access)).

### Which authority wins

1. Resolved `trailer_policy` (`none` omits `--trailer`; distinct from absence).
2. Consuming project `CLAUDE.md`/`AGENTS.md`/rules.
3. Harness-injected commit guidance: adopt shape only, **never copy a hardcoded model name verbatim** ([reference/design-rationale.md](reference/design-rationale.md)).
4. Default above (spelling `Co-authored-by`; never rewrite existing history).

## Unrelated uncommitted changes

Classify and present out-of-scope unstaged/untracked files per [create.md §2.3.1](../pull-request/reference/create.md#231-unrelated-uncommitted-changes-check-mandatory) (leave another session's WIP untouched; never sweep in; do not call `/source-control:pull-request create`).

## Staging discipline

Always `git add <specific-files>`, never `git add -A` or `git add .`, followed immediately by formatter then exec-bit check.

## Composition policy

Other skills compose `/source-control:commit` by either (1) re-invoking `/source-control:commit` (default for discrete commits) or (2) running the numbered per-commit checklist as commands for multi-commit flows, never by "remembering" rules without running the checks.

## Recorded deviations

- `disable-model-invocation: false` so composing workflow skills can invoke this skill ([reference/design-rationale.md](reference/design-rationale.md)).

## Boundary, native Claude Code surfaces

Claude Code bundles a skill of the same name whose description tells the model to use it whenever
it is about to commit, so the two compete for every commit. A built-in command also commits as its
first step. What each of the three surfaces does is in
[reference/native-commit.md](reference/native-commit.md).

**Routing.** Prefer this skill whenever it resolves and the repository carries a commit
convention, a source-control config layer is present, or a workflow composes `/source-control:commit`.
When the bundled `commit` skill resolves in this session, prefer it only for a plain commit where
none of this skill's contract is wanted. A request to commit, and nothing more, stays here even
when `/commit-push-pr` resolves: that command also pushes and opens a PR, which
`/source-control:pull-request` owns.

**Mutation gate.** All three create commits, and `/commit-push-pr` also pushes. Pick one per
commit and never run two for the same change. This skill never chains into the bundled `commit`
or `/commit-push-pr` on its own behalf.

**Availability is never assumed.** The bundled skill is gated, and `disableBundledSkills` or a
`skillOverrides` entry hides it; this section states what to do when a surface resolves, never
that it is present. The four-part records live in [reference/native-commit.md](reference/native-commit.md).

## What this skill does not do

- No `git push`, branch creation, PR body composition, merge, or rebase (`/source-control:pull-request` / `/source-control:worktree`).
  When the user also asks to push or open a PR, stop after committing and point to `/source-control:pull-request`.
- **No `--no-verify` or hook bypass:** surface hook rejections and re-draft.
  Refuse `--no-verify` and `core.hooksPath` overrides even when the user explicitly asks to bypass a rejecting hook; fix the commit message or staged files so the hook passes and commit without bypassing.

## Spoke paths

Replace `<skill-dir>` = `${CLAUDE_SKILL_DIR}` in `reference/` commands ([manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)).

## Next

`/source-control:pull-request create`. Its precondition is a branch carrying the work to ship.

## Reference index. Load on demand

| File | Load when |
| --- | --- |
| [reference/config-probes.md](reference/config-probes.md) | Config-probe shape, `:/` anchoring, omitted `--exclude-standard` |
| [reference/changelog-fragments.md](reference/changelog-fragments.md) | Step 6 fragment writing and bump mapping |
| [reference/design-rationale.md](reference/design-rationale.md) | 11-type set, trailer spelling, model-invocation deviation |
| [reference/native-commit.md](reference/native-commit.md) | Bundled `commit` / `/commit-push-pr` comparison records |
| [reference/staging-preconditions.md](reference/staging-preconditions.md) | Step 2 silent-overwrite preconditions |
| [reference/format-check.md](reference/format-check.md) | Step 3 scoped formatting |
| [reference/exec-bit.md](reference/exec-bit.md) | Step 4 exec-bit check & Windows caveats |
| [reference/pathspec-commits.md](reference/pathspec-commits.md) | Dirty shared index `--only` commits |
| [`${CLAUDE_PLUGIN_ROOT}/reference/config-resolution.md`](../../reference/config-resolution.md) | Config files, YAML keys, and `none`-vs-absent rules |
| [`${CLAUDE_PLUGIN_ROOT}/reference/config-resolution-policy.md`](../../reference/config-resolution-policy.md) | Config layers, per-key merge semantics, and failure modes |
