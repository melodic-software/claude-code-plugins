# code-tidying

A Claude Code plugin for **structure-only** codebase improvement, applying Kent
Beck's *Tidy First?* discipline agentically: small named tidyings, separated
from behavioral changes by commit and by PR, under the shared PR scope budget
shipped as [`reference/pr-scope-budget.md`](reference/pr-scope-budget.md).

Seven skills, one capability:

- **`/code-tidying:remove-comments`**. Removes the comments in a diff or target
  that do not earn their keep (a clean tree widens to the branch diff, then to
  the whole repository in safe mode, ranked by exposure and comment
  payload), under a posture: `necessary` (the default) keeps only machine-read
  directives, license headers, `TODO(#issue)` markers and a
  [keep list](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/comment-keep-list/README.md)
  (the shipped one is the comment rule: only what is outside the codebase stays, and it cites its
  source; a repository can supply its own), turning every other warning into a reshape flag;
  `explanatory` (opt-in) keeps every terse,
  load-bearing comment code cannot express; `none` (opt-in) keeps only the
  first three and public-API doc comments.
  Zero-information comments are deleted, code-expressible ones dissolve into
  names and structure via behavior-preserving refactoring first. Deletions and
  function-local renames apply behind a token-level proof (`change-shape.py`, so
  they act on a repository with no test suite); additive refactors need a
  discovered test net; interface-creating ones are proposal-first. `safe`
  restricts applied edits to removals, `report` applies nothing, and no
  posture loosens a gate. The triage and the comment-only edits run in the
  `code-tidying:comment-reviewer` agent, a fresh reader; the skill checks its
  diff and applies any code moves. Its `audit` action is the read-only
  classifier for out-of-context comment residue (history narration, plan and
  session references, conversational antecedents, ticket and PR
  back-references, origin notes, workarounds with no link or removal
  condition). Ships a comment census with a token estimate and a
  cross-language commented-out-code detector, and probes its reading layers
  (`scc`, `pygments`, `tree-sitter`, `pwsh`, `ruff`, `ast-grep`) at run time,
  naming what each absent one costs.
- **`/code-tidying:audit-comment-residue`**. Flags out-of-context comment residue
  and edits nothing, by running `remove-comments`' `audit` action.
- **`/code-tidying:tidy`**. Proactively hunts a rotated, glob-scoped *focus area* of
  the codebase for safe structural improvements (Beck's 15 tidyings + a Fowler
  subset + prose tidyings), applies scope-budgeted edits, and ships one tight
  structure-only PR. Scope is a rotated focus area or an ad hoc glob
  (`tidy [dry-run] <glob>...`). `in-place` skips the branch and PR and leaves the
  edits staged; `in-place=commit` makes one commit. Overflow is listed as deferred items in the
  report, never silently dropped, and filed as work items only when you ask.
  Commits and the PR title follow the repository's commit convention.
- **`/code-tidying:batch-simplify`**. Sweeps files through grouped,
  dependency-ordered simplification waves in one of three scope modes:
  a time window (`48h` default, `7d`, ...), the current branch, or `repo`.
  Per-group verification and a fix-first deferral contract throughout:
  deferrals are resolved in the same run rather than filed as issues, and only
  items needing a human decision or a genuinely huge refactor survive to the
  report. Each group's simplifier agent also runs
  `tidy-diff`'s generated-code residue pass; when the bundled `simplify` handled
  the group, a separate agent runs it. A fix that changes behavior is
  deferred for a human decision, never applied. The whole-repository mode
  never starts on its own: it takes a `repo` argument, a request to clean a
  whole file or path, or a yes to the offer an empty scan makes. It gates on a
  confirmed inventory, runs a per-group refutation verifier at the `standard`
  and `strict` verification levels, and delivers one feature branch and one PR
  for the whole run, with per-group commits. `repo <path>` cleans a whole file
  or directory of AI-written code, not just what changed in it. Use it when you
  forgot to run `/simplify` after each task, or to sweep a repository that
  never had one. `in-place` (repo mode) runs on the
  current branch with no new branch or PR and leaves the edits staged, or
  `in-place=commit` makes one commit.
- **`/code-tidying:tidy-diff`**. Tidies one change's own lines before its
  commit, scoped by a file-and-line list the caller writes (no branch or base
  ref, so it runs on a detached head): a behavior-preserving simplify pass,
  proven class-A comment deletions and a generated-code residue pass (swallowed
  errors, silent fallbacks, silencing casts, debug logs; a fix that changes
  behavior comes back as a proposal) on code, then `/docs-hygiene:write-for-agents`
  or `write-for-humans` and `/ai-slop:audit fix` on markdown, within an
  optional turn budget. It stages and commits nothing. The issue lane runs it
  on a small single-area change before its one push.
- **`/code-tidying:audit-dead-code`**, a whole-repo hunt for code
  nothing reaches any more, across four labeled analyzers of deliberately unequal
  confidence (knip for TS/JS, vulture for Python, gopls for Go's unexported
  symbols, and a portable grep analyzer for shell and PowerShell symbols, JS/TS
  symbols outside a `package.json` root, C# declarations read as text, plus
  unreferenced source files with a recognized extension). Every
  candidate is adjudicated against the dynamic-usage evidence static analyzers
  are blind to and lands as `dead`, `uncertain`, or `alive`. Reports in-session
  and changes nothing, unless the request asks to delete: then it removes only the
  `dead` ones and leaves the change uncommitted.
- **`/code-tidying:setup`**. `check` inspects the tracked
  `.claude/tidy-areas/<area>.md` project focus areas read-only (presence, required
  sections, leftover placeholders, tracked-not-ignored), validates the optional
  `.claude/code-tidying/exclusion-overrides.md`, and reports the stored
  `hard_exclusions` posture; `apply` interviews the
  repo and scaffolds those focus area files from the bundled templates, so `tidy`
  resolves project-specific scope globs deterministically instead of falling back
  to the generic bundled focus areas. Re-runnable to add or retune focus areas.

Neither `tidy` nor `batch-simplify` is `/simplify` itself: `/simplify` refines the diff you just
wrote; `batch-simplify` catches up on a window of them; `tidy` hunts drift no
one has filed yet.

## Focus areas, the extension surface

`tidy` operates on focus areas. Bundled focus areas cover surfaces that look the same in
most repos (`shell-tooling`, `docs-prose`); your project defines its own focus areas
by dropping files into **`.claude/tidy-areas/<area>.md`**, which take
precedence over bundled focus areas of the same name. Copy the closest scaffold from
the plugin's `skills/tidy/templates/` (dependency-root, host-wiring, apps,
polyglot-services patterns) and fill in your scope globs, watch-for patterns,
exclusions, and verification commands. This surface does not resolve user-global
layers or `*.local.*` personal overrides. The bundled focus area is the portable baseline, and
personal variation is limited to focus area names the team does not track: an uncommitted
`.claude/tidy-areas/<area>.md` never added to the index (see `setup` and the
[config-cascade contract](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/config-cascade/README.md)).

## Safety model

- **Structure-only, always.** A "tidying" that breaks a test was secretly
  behavioral. It gets backed out, not shipped.
- **Hard/soft exclusions** gate every run: agent and CI configuration, hook
  chains, and lint configs are not touched by default; unverifiable areas
  (browser UI, auth flows, DB migrations) are deferred, not edited. Your
  project's own `CLAUDE.md` / rules extend both lists.
- **The hard path list is overridable**, through three channels that only ever
  subtract from it: an `override` argument on `tidy`, `remove-comments`, and
  `batch-simplify` (this run), the `hard_exclusions` option below (this
  operator), and a tracked `.claude/code-tidying/exclusion-overrides.md` of
  root-relative globs (this repository), resolved per path in that order. So
  `/code-tidying:remove-comments override ruff.toml` triages a file the list
  would otherwise drop. Every lifted path is named in the run's report beside
  the channel that lifted it. What no channel lifts: the behavioral guards
  (structure-only is the skills' contract, not a path limit), the work-tracking
  exclusions, and the self-update focus area's protection of this plugin's own
  contract surface.
- **Backlog throttle**: open `chore/tidy-*` PRs at the `tidy_max_open` limit
  (default 3, [reference/config.md](reference/config.md)) stop the run instead
  of piling on (bundled `open-pr-count.sh`, network access via your own `gh`
  auth).
- **The skill never merges.** The repository's merge lane, where it has one, or
  a person merges a tidy PR.

## Works in any repo

- Self-contained: taxonomy, scope budget, exclusion lists, focus area
  templates, and the throttle script all ship inside the plugin under
  `${CLAUDE_PLUGIN_ROOT}`. The bundled scripts require **Bash 4.3+** (they use
  `mapfile`, case-conversion expansions, and namerefs). On native Windows, install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows)
  so they run under Git Bash; the scripts already handle CRLF and
  drive-letter paths.
- Graceful degrade: if the `discovery` plugin is installed, `tidy` reads a large
  scope through `/discovery:explore`; if `work-items` is
  installed, deferrals you ask to file go through `/work-items:track add`; if
  `code-simplifier` (or legacy `pr-review-toolkit`) is installed, batch-simplify uses its
  `code-simplifier` agent. Absent any of them, the skills fall back to reading
  inline, `gh issue create`, and general-purpose agents.
- Reads your conventions, assumes none: canonical build/test/lint commands,
  protected paths, and unverifiable areas come from your own project context.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install code-tidying@melodic-software
```

## Configuration

Eight `userConfig` options. Six tune `remove-comments`, and none of them
loosens a gate: they set what a run removes, never what it may apply without a
proof. They also read from a team file and its personal override, which win over `userConfig`
in that order: `comment_posture`, `comment_keep_list` and `class_c_max_lines` from
`<home>/comment-policy.yaml` and `<home>/comment-policy.local.yaml` (schema:
`schemas/comment-policy.schema.json`), the other three from `<home>/code-tidying.yaml` and
`<home>/code-tidying.local.yaml` (schema: `schemas/code-tidying.schema.json`), `<home>` being the
bound convention home, else `docs/conventions`. Below the team file, an org baseline, read from the
repository that `standards_repository` in `<home>/source-control.yaml` names, else from
`<home>/comment-policy.org.yaml`, can set
the policy keys for every repository at once; a team file may tighten its posture, lint level and
doc-comment limits, never loosen them. [reference/config.md](reference/config.md) maps every key to its file.
`git_hooks_auto_refresh` is described in the [Options reference](#options-reference).
`hard_exclusions` is `userConfig` only: it is the personal-posture channel of the exclusion override
above, and loosening is its whole job:

| Option | Default | Effect |
|---|---|---|
| `hard_exclusions` | `enforce` | `enforce` keeps every GLOBAL HARD **path** entry blocking; `advisory` reports each match and blocks nothing, so runs may reach lint config, agent config, CI workflows, and hook chains. Path entries only: the behavioral guards, the work-tracking entries, and the self-update protections hold at either value. |
| `comment_posture` | `auto` | `auto` is `necessary`; `none`, `necessary` and `explanatory` fix it. The per-run tokens `safe`, `none`, `necessary` and `explanatory` beat this value, `safe` first. |
| `comment_keep_list` | `default` | What `necessary` keeps above the floor. `default` is the shipped [keep list](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/comment-keep-list/README.md); a repository-relative path to your own criteria file replaces it. The floor stays under every list, and a run names a non-shipped list in its report. |
| `comment_edit_scope` | `diff` | `diff` triages only the comments on lines a change adds; `files` triages every comment in each changed file. |
| `encode_constraints_unattended` | `false` | `true` lets an unattended run encode a constraint comment as a test, assertion or lint rule without asking; `false` offers it in the report. |
| `class_c_max_lines` | `2` | Line budget for a kept (class-C) comment before it is rewritten. |
| `apply_local_renames` | `true` | Apply a function-local rename that `change-shape.py` certifies as RENAME-ONLY even with no test net; `false` proposes it. |

Everything else routes through
`.claude/tidy-areas/` focus area files, the optional
`.claude/code-tidying/exclusion-overrides.md`, and your project's own `CLAUDE.md` /
`.claude/rules` (protected paths, verification commands). Run
**`/code-tidying:setup apply`** to interview your repo and scaffold those focus area files
from the bundled templates (or `check` to inspect existing focus areas, validate the
overrides file, and report the stored `hard_exclusions` posture read-only). It is
idempotent and safe to re-run to add or retune focus areas.

### Option details

**`hard_exclusions`.** The GLOBAL HARD path list lives in `skills/tidy/reference/exclusions.md`.
`advisory` is the standing form of the per-run override argument. A skill that reads an empty,
unexpanded, or unrecognized value treats it as `enforce`.

**`comment_posture`.** `explanatory` holds every kept comment to the earn-its-keep test and
`class_c_max_lines`, rewriting one over the budget terser; `necessary`, the default, keeps only the
floor (machine-read directives, suppression justifications, license headers, `TODO(#issue)` markers)
and the `comment_keep_list` list, deleting every other comment with
its narrative staged and a reshape flag naming the symbol; `none` keeps only the floor and public-API
doc comments. Old values still resolve: `strict` and `balanced` as `explanatory`, `conservative` as
`explanatory` with `safe`, `aggressive` as `necessary`. No posture loosens a gate: every applied
deletion still carries the token proof and every tier-2 or tier-3 move still needs a test net. A
value outside the set is named and its layer dropped.

### Comment lint (git hook and CI)

A `pre-commit` git-hook entry, `comment-lint`, fails a comment a change adds outside the comment
posture, or one a change leaves in place after removing the link or directive that let it pass. It
detects and never edits; `/code-tidying:remove-comments` is the fix. Its files are byte copies of an
engine that the publisher's CI runs too, so both judge a comment alike;
[`git-hooks/engine-source.txt`](git-hooks/engine-source.txt) records the commit they come from.
Pointer: the engine's source is [`melodic-software/standards`](https://github.com/melodic-software/standards/tree/main/components/lefthook/comment-lint).

Seven team-file settings drive it, all read from `<home>/comment-policy.yaml`, or `conventions.commentPolicy`
in the root `automation.json` where that sets the key, over the org baseline (the named
standards repository's, else `<home>/comment-policy.org.yaml`), with no personal override and no `userConfig` option; the lists
join both files' entries, and the team file may tighten the org `comment_lint`, `doc_scope` and
`doc_max_lines`, never loosen them:

| Setting | Default | Effect |
|---|---|---|
| `comment_lint` | `off` | `off` runs nothing; `report` prints the findings and exits 0; `block` prints them and fails the commit. `off` is the kill switch. |
| `comment_lint_allow` | `[]` | Extended regular expressions (matched with `grep -E`) for the repository's own comment markers, such as a gate's `# silent-skip-ok:`, and for a tool directive the built-in list lacks. A comment whose text matches one passes. |
| `comment_lint_exclude` | `[]` | Repository-relative path globs of files the lint skips, each skip named on stderr; no other check reads it. `*` and `?` match within one path segment, `**` spans segments (`**/` also matches none), and every other character is literal. For files whose comments are not the repository's own, such as vendored copies kept byte-identical; keep each entry as narrow as those files need and state its justification in a comment beside it. |
| `comment_lint_keep_opening` | `[]` | Repository-relative path globs, in `comment_lint_exclude`'s syntax, of files whose opening comment block passes: the comment lines after an optional shebang and any blank or `set -` lines, up to the first other line. Every other comment in the file is judged as before. For a summary a person reads before running the file, such as an eval scaffold's; keep each entry as narrow as those files need and state its justification in a comment beside it. |
| `doc_scope` | `all` | Which doc comments pass. `all`: every one. `public`: only those that code outside the repository relies on or a tool turns into docs or help. `none`: none but the text a program reads. |
| `doc_max_lines` | none | Lines of text one doc comment may hold, 1 to 40, without markers, tags, help keywords and the lines on a parameter, a result, an error or an example. |

The posture comes from `comment_posture` in the team file and its personal override. A git hook
runs outside Claude Code, so a `userConfig` posture never reaches it; unset reads as `auto`, which
is `necessary`. Under `explanatory` (and `strict`, `balanced`, `conservative`) the lint does not
run.

A comment is a comment token of the pygments lexer for the file's name in any letter case (`.jsonc`
read as JSON, `.psd1` as PowerShell, `.csproj`, `.props` and `.targets` as XML), or for an
extensionless script, its shebang. A `.tmpl` file is read as the file it renders to: the suffix
dropped and the [chezmoi source prefixes](https://www.chezmoi.io/reference/source-state-attributes/)
mapped (`dot_` to a leading dot; `create_`, `encrypted_`, `private_`, `executable_`, `readonly_`,
`empty_`, `modify_`, `symlink_`, `run_`, `once_`, `onchange_`, `before_` and `after_` dropped;
`literal_` dropped and the mapping stopped), with each `{{ }}` action blanked to spaces so lines
and columns hold; an action that renders a value next to a character ends in `_`, so
`value={{ .v }}#x` holds no comment. A shebang counts on its first non-blank line and on the first
line of each block branch (`{{ if }}`, `{{ else }}` and the like) that can open the render, meaning
no text outside a nested block rendered before it; the opening-header rules apply after each such
shebang. A `modify_` template is a script, read by its shebang alone, and a `symlink_`
template holds a link target, so it gets no verdict. Any other template gets a verdict only when that file is one the lint judges (the rule below):
`README.md.tmpl` and `config.json.tmpl` get none, as their targets get none. A `{{/* */}}` comment
over more than one line is judged in every template. The lint judges
files whose extension `scripts/code-extensions.txt` lists and extensionless files whose first line
matches `scripts/code-shebang.ere` (an sh, bash, dash, zsh, node or python3 shebang, or a
`# shellcheck shell=` directive for sh, bash or dash), skips a file
whose first 10 lines hold a line matching `scripts/generated-marker.ere` (in a template, only inside
a `{{/* */}}` comment), and judges only the lines
the change adds, plus a comment beside them that passed before the change and fails after it (not in a
merge). A marker counts after a comment token (`#`, `//`, `/*`, `*`, `<!--`, `--`, `;` or
`%`), or on a line with no token (a docstring or block comment body) only when no `:`, `"`, `'` or
`=` comes before it, so a string, a YAML or JSON value, or a description that mentions a marker
skips nothing. It counts `@generated` anywhere in the comment, and `sync-managed`
at the end of the line or before punctuation, `file`, `copy` or `from`, so `sync-managed by <tool>`
counts for nothing. It counts `do not edit` only as a whole-file notice: at the
end of the line, before punctuation or `this file`, `this copy`, `by hand`, `manually` or
`directly`, or on a line that also says `generated`. A hand-written `# do not edit the order
below` is judged. Under
`necessary` these pass:

1. A shebang on line 1 (a template's first rendered line), an encoding cookie on line 1 or 2.
2. A tool directive in the form its tool reads: lint, type-checker, coverage and scanner pragmas,
   editor modelines. Prose that only starts with a tool's name fails. A `region` marker passes when
   it has its `endregion` partner, nested pairs included.
3. A comment run with a license or copyright cue.
4. `TODO(#issue)`. A `TODO` that names no issue fails, whatever else the comment holds, such as a link;
   a comment that only mentions the word writes to-do.
5. A trailing comment on a `uses:` line pinned to a full commit id, and in a
   `.github/workflows/*.yml` or `*.yaml` file, on a `<scope>: read|write|none` entry of a workflow
   or job `permissions:` block other than `contents: read`: the reason zizmor's
   [`undocumented-permissions`](https://docs.zizmor.sh/audits/#undocumented-permissions) audit
   asks for.
6. A structured doc comment within `doc_scope` and `doc_max_lines`: a docstring, `///`, `/** */`,
   PowerShell comment-based help, a Go comment directly above an exported declaration. A script's
   opening `#` header is not one. Text a program reads passes at any scope and length: help a
   script prints, and JSDoc types a type checker reads.
   Pointer: [what `public` keeps in each language](https://github.com/melodic-software/standards/blob/main/components/comment-policy/README.md#doc-comments).
7. A comment paragraph holding a URL or an RFC number, when it runs at most `class_c_max_lines`
   lines (team file or personal override, default 2), and the blank lines (only comment markers)
   of the same comment. A paragraph is the consecutive comment lines holding a word character,
   less any line that passes by its own shape above; the other paragraphs of that comment, and a
   punctuation-only line such as `// ----`, are judged on their own.
8. PowerShell `#Requires` and the signature block, and a suppression's reason on the waiver's line or
   the line before it.
9. In a script's opening `#` comment block (the comment lines that start the file, after any
    shebang), an `Exit`, `Exit codes` or `Exits` heading line and its entries: a line starting
    with a status number then text, and that entry's continuation lines, indented deeper than the
    number. The heading line may hold the first entry, as in `# Exit 2: usage`. The rest of that
    header still fails.

Under `none`, all but 7 and 9 pass. Any other added comment prints `<path>:<line>:`, the posture it
breaks and the fix. A doc comment that fails prints one finding with what it documents and the key it
breaks. Closing lines name what is not a fix, such as a reworded comment or a `comment_lint_exclude` entry,
with separate lines for a `TODO` and for a doc comment. A
cited outside constraint passes through its link or RFC number.

The lint also judges paths the comment pass excludes by default, such as a workflow file or a hook
manager's config. Fix a finding there by hand, or run the pass with its `override` argument.

Install it with `/code-tidying:setup apply install-git-hooks`; `check` reports its drift, and the
session-start probe names a missing or stale copy. It needs `python3` with pygments importable
(`python3 -m pip install pygments`); either missing follows the check-placement skip key,
`git -c checks.skipmissing=python3` or `checks.skipmissing=pygments`.
[`git-hooks/requirements.txt`](git-hooks/requirements.txt) pins the pygments version; one notice names
an installed version that differs. A tool failure, such as a file the comment reader cannot read or an
invalid `comment_lint_allow` pattern, exits 2 under `report` and `block`. An `automation.json` that
cannot be read exits 2 at every level, and so does one where a setting above, or an entry of a list, is
not one line of text, a number, true or false. A `comment_lint` level there or in a comment-policy file
that is not `off`, `report` or `block`, is empty or is set twice, or a file that sets it and does not
parse, exits 2 too: the message names the file and the fix.

**CI.** CI re-runs the lint on each change, judged against the base branch's settings, so a commit
that skipped the hook is still checked and a branch cannot lower its own level. The plugin ships
the script; `/code-tidying:setup apply install-ci` writes the step that calls it. It finds the
repository's CI system from the files present, reads how the existing jobs get Python and their
change's commits, asks only what that leaves open, and proposes the step in that system's own
format and the repository's conventions, written only on your yes. No CI system is a default and no
vendor template ships. `/code-tidying:setup check` reports the job that runs the script, or the
drift when a call no longer matches its interface.

```text
bash git-hooks/comment-lint-ci.sh <head> <base>
```

`<head>` is the change's head commit, `<base>` the ref it merges into (such as `origin/main`) or a
commit id; run it from inside the clone, with history back to their merge base and Python 3 with
pygments on `PATH`. It adds a detached worktree at the merge base without checking files out, takes
`AGENTS.md`, `CLAUDE.md`, `automation.json` and the home's settings files (those
`scripts/comment-settings.sh --files` names) as the merge base holds them, stages the files of
`<head>` over it so the change is the staged diff (only a setting that cannot be read from `automation.json`
there, or a `comment_lint` level that is refused in a settings file, comes from `<head>`, so that a
change can repair it), runs `comment-lint.sh` from beside itself, and removes the worktree. It exits
with the lint's status
(1 on a finding under `block`, 2 on a tool failure) and 2 on a usage error. A shared install
(`apply install-git-hooks scope=shared`) commits it under `.githooks/code-tidying/` beside the
hook.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `hard_exclusions` | string | `"enforce"` | How tidy, remove-comments, and batch-simplify treat the GLOBAL HARD path list. enforce (default) drops a listed path before triage; advisory reports it per path and never blocks, so a run may edit lint config, agent config, CI workflows, and hook chains. |
| `comment_posture` | string | `"auto"` | Which comments remove-comments keeps. auto (default): necessary. none: only directives, license headers, TODO(#issue) and public doc comments. necessary: those plus the keep list (comment_keep_list). explanatory: whatever passes the earn-its-keep test. |
| `comment_keep_list` | string | `"default"` | What the necessary posture keeps above the floor. default: the shipped list (cited outside constraints, public API doc comments, and exit-code lists that a tool or caller reads). A repository-relative path: that file's criteria replace the shipped list; the floor always stays. |
| `comment_edit_scope` | string | `"diff"` | Which comments remove-comments triages on the uncommitted and branch scope rungs. diff (default): only comments on the lines the change adds. files: every comment in each changed file. An explicit target and the repository rung are always whole files. |
| `encode_constraints_unattended` | boolean | `false` | When true, an unattended remove-comments run may encode a constraint comment as a test, assertion or lint rule without asking, behind its tier's gate. When false (default), it offers the encoding in its report. |
| `class_c_max_lines` | number, *min 1, max 40* | `2` | Lines a kept (class-C) comment may run before remove-comments rewrites it terser, staging any removed narrative for the commit message. A genuinely load-bearing multi-line contract may exceed it when the report says why. |
| `apply_local_renames` | boolean | `true` | When true (default), a function-local Rename Variable whose edit change-shape.py certifies as RENAME-ONLY is applied and reported with its identifier mapping even when no test net is discovered. When false, such renames are proposed. |
| `git_hooks_auto_refresh` | boolean | `false` | Automatically refreshes local git-hook copies at session start when every entry for this plugin is stale and older than the running plugin. Off by default. Rewrites the shared local hooks directory for every worktree of the clone; never overwrites modified or declined entries. |

### How to set these

Set the options above for `code-tidying@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
