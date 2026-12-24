# code-tidying: consumer configuration

The tidy and verification team layer is `<home>/code-tidying.yaml`, validated by
[`schemas/code-tidying.schema.json`](../schemas/code-tidying.schema.json). `<home>` is the convention
home the repository binds in its root instruction file, `docs/conventions` when it binds none or
declined one. `/code-tidying:tidy` works with zero config: every key it reads has a default.

| Key | Values | Default | Meaning |
|---|---|---|---|
| `tidy_max_open` | integer, 1 or more | `3` | At most this many `chore/tidy-*` pull requests open at once: `/code-tidying:tidy` stops at it, and an automated tidy batch opens only the difference. |
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | How much independent checking `/code-tidying:batch-simplify` runs (Phase 6: the repo-mode refutation verifier, and under `strict` a verifier in the diff-scoped modes too) and `/code-tidying:tidy` runs (Phase G: the fresh-context reviewer at `standard` and `strict`, with `strict` adding a behavior-change check), read by `lib/read-verification.sh` from the default branch's committed copy only, never `tidy-setting.sh`; a skill entry beats the plugin value; unlike the invalid-value rule below, an invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](../../../docs/contracts/verification-level/README.md#resolution)). |

`skills/tidy/scripts/tidy-setting.sh <key>` is the one reader. It prints the value and the layer
that supplied it. A value outside the table, or a file that does not parse, is reported with its file
and key, and the key resolves to its default. At a root that is `$HOME`, an ancestor of it, or not a
git working tree, or under a broken pointer, the team layer does not apply.

The surface has the plugin default and the team layer only: no `userConfig` option and no personal
override, because the limit protects a shared review queue.

## Which file holds which key

A key belongs to the comment policy when it decides which comments may exist: the comment lint reads
it, or it changes what the `necessary` posture keeps. A key that only tunes how
`/code-tidying:remove-comments` edits stays in `code-tidying.yaml`.

| Key | Team file | Personal override | Readers |
|---|---|---|---|
| `comment_posture` | `comment-policy.yaml` | `comment-policy.local.yaml` | comment lint, `/code-tidying:remove-comments`, `/code-tidying:tidy` |
| `comment_keep_list` | `comment-policy.yaml` | `comment-policy.local.yaml` | `/code-tidying:remove-comments` |
| `class_c_max_lines` | `comment-policy.yaml` | `comment-policy.local.yaml` | comment lint, `/code-tidying:remove-comments` |
| `doc_scope`, `doc_max_lines` | `comment-policy.yaml` | none: team file only | comment lint, `/code-tidying:remove-comments` |
| `comment_lint`, `comment_lint_allow`, `comment_lint_exclude`, `comment_lint_keep_opening` | `comment-policy.yaml` | none: team file only | comment lint |
| `comment_edit_scope`, `encode_constraints_unattended`, `apply_local_renames` | `code-tidying.yaml` | `code-tidying.local.yaml` | `/code-tidying:remove-comments` |
| `tidy_max_open`, `verification`, `verification_skills` | `code-tidying.yaml` | none | the readers in the table above |

Every file sits in `<home>`. `comment-policy.yaml` is validated by
[`schemas/comment-policy.schema.json`](../schemas/comment-policy.schema.json), which serves the
personal override and the org baseline too. `scripts/comment-settings.sh` is the one reader of the
comment and remover keys; its `--files` prints the five file names in read order, after
`source-control.yaml`, which can name a standards repository.

The org baseline is the lowest file layer for the policy keys. A repository whose
`<home>/source-control.yaml` sets `standards_repository: <owner>/<repo>` takes it from a checkout of
that repository, `components/comment-policy/comment-policy.org.yaml` in the checkout lefthook keeps in
the clone (`<git common dir>/info/lefthook-remotes/<repo>-main`, when its origin is that repository);
for the engine's own source repository ([README](../README.md#comment-lint-git-hook-and-ci)), `STANDARDS_DIR` goes first. The output then names
`<owner>/<repo>:components/comment-policy/comment-policy.org.yaml` as the file, and the repository's
own `<home>/comment-policy.org.yaml` is not read: one that differs is named on stderr. Nothing is
fetched: with no checkout, that own file is the baseline, and without one `comment_lint` and
`comment_posture` each get an `invalid` line that says so and gives the fix, and the other layers
still apply. A checkout of that source repository with no valid value for those two keys is an
error (exit 3). The plugin ships no baseline, so a repository with neither the file nor the key
resolves from its own files. Against the baseline:

- Each lint list is the org entries, then the team entries, each entry once.
- A key under `conventions.commentPolicy` in the root `automation.json` replaces the same key of the
  team file and follows the team file's rules, and `conventions.standardsRepository` there goes
  before `standards_repository`; `none` or `false` there is final and names no repository,
  whatever `standards_repository` says. Reading it needs `jq` or `node`. When
  the file is not one readable JSON object, or a value there has the wrong form, no setting is read:
  the reader exits 4 and names the fix. `auto_policy_path` in
  `scripts/comment-settings.sh` holds the names there, for example `lint` for `comment_lint`.
- The team file may tighten `comment_lint` (`off` < `report` < `block`), `comment_posture`
  (`explanatory` < `necessary` < `none`; a deprecated value ranks as the posture it reads as),
  `doc_scope` (`all` < `public` < `none`) and `doc_max_lines` (a lower number), never
  loosen them: a looser team value is named on stderr and the org value stands.
- For `comment_keep_list` and `class_c_max_lines` the team value wins.
- The personal override keeps its rules above: it may set `comment_posture`, `comment_keep_list`
  and `class_c_max_lines`, and never a team-only key.

A layer whose comment-policy file does not set a policy key is read from the same layer's
code-tidying file for it. A comment-policy file that sets the key, with a valid value or not, wins,
so an invalid value there is dropped and never falls through to the code-tidying copy. An invalid
`comment_lint` in the org or team layer is not dropped: no setting is read, and the reader exits 4
and names the fix. A personal value beats the team value whichever file supplies each. Every run names on stderr each
code-tidying file that still sets a policy key, with the keys to move, and names a team-only key
(`comment_lint`, `doc_scope`, `doc_max_lines` or a lint list) in `code-tidying.local.yaml` as one to delete,
since no personal file supplies it; retirement records
`code-tidying-r001` and `code-tidying-r002` report the same keys in `/code-tidying:setup check`, and
`apply` moves them.

The hard-exclusion option and the focus area files are separate surfaces, described in the
[README](../README.md) and `skills/tidy/SKILL.md`.
