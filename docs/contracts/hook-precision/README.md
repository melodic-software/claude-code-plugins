# Hook precision: false-positive discipline for plugin hooks

Owner doc for the precision discipline every plugin hook follows so it fires on what it targets and stays
quiet on everything else. The [plugin philosophy](../../plugin-philosophy.md) owns the posture rule: an
advisory hook is a nudge, a guard must not block legitimate work. This doc owns the *precision shape* that
keeps both true: the recurring ways a hook over-fires, and the discipline that turns each production false
positive into a regression test instead of a re-filed issue.

Guardrails hooks repeatedly shipped false-positive over-fires, each found by a babysit worker on a real
pass, hand-filed and fixed in isolation. The classes below are those over-fires
generalized; the discipline after them makes the next false positive fail a test instead of surfacing in
production.

## The rules

Seven rules for what a hook matches, how it reads its input, and which paths it acts on. The discipline after
them turns every next over-fire into a committed regression test. A hook is precise when it matches the
*structure* it targets, reads its input safely, and scopes its check to what actually changed.

1. **Diff-scope `PostToolUse:Edit` checks to the changed hunk.** An Edit hook that scans the whole file
   warns on pre-existing lines the edit never touched. Check only the edited region (the tool payload's new
   content); scan the whole file only for a new-file Write, where every line is genuinely new.
2. **Match structural producers, not token co-occurrence, and ignore tokens inside quoted arguments.** A
   guard that greps for `echo` and `>` anywhere in a command string fires on any command whose quoted
   arguments merely mention them. Parse the command's structure and treat quoted spans as inert data, not
   executable tokens.
3. **Bound every stdin read; never parse the inherited fd0 directly.** A hook that runs `jq` against fd0
   unbounded stalls when a Win32 pipe delivers EOF late, hanging the tool call along with it. Buffer stdin
   once through the bounded reader, then parse every field from the buffer.
4. **Prefer either/or marker logic where "already-canonical → stay quiet" is the intent.** When any one
   marker proves the input is already canonical, requiring a *conjunction* of markers makes the hook fire on
   canonical input that happens to omit an optional second marker. Gate on the single marker that proves
   canonicality, and prefer the one that survives literal-stripping.
5. **Gate path detection on the discovered checkout, not the raw project dir.** A repo-path branch that
   matches the project dir as a literal substring flags every absolute path under it when the project dir is
   (or is under) the user's home. Resolve the enclosing git toplevel and compare *that* against home;
   suppress the branch when the checkout root is home or an ancestor of it.
6. **Leave a gitignored path alone.** A format or lint hook neither rewrites nor reports on a file the
   repository gitignores, unless the plugin's `<plugin>_lint_gitignored` option is `true` (the spelling
   `markdown_format_lint_gitignored` set). A rewrite of an ignored file has no `git checkout` to undo it,
   and findings on a scratch tier the repository excluded are noise. Decide with `git check-ignore` from
   the file's own directory, so every `.gitignore`, `.git/info/exclude`, and the global excludes file
   apply. Let the index answer, so a tracked file matching an ignore pattern stays in scope. Clear an
   inherited `GIT_DIR`/`GIT_WORK_TREE` first, so a wrapper's repository cannot answer for the file's own.
   Fail toward acting: git absent, no repository, or a `check-ignore` error runs the hook as before,
   because a skip that fired on an error would disable the hook invisibly. The counter-case, a developer
   who wants an ignored local script formatted, is what the opt-in is for. The shared implementation for
   the eight hooks is `hook::gitignored_out_of_scope` in `lib/hook-git.sh`. They skip a
   gitignored file by default and run on it only with the `<plugin>_lint_gitignored` opt-in; that is the
   maintainer's decision on #4671.

   This matches the tools' own defaults when they walk a tree. It does not match what they do for a path
   the hook names on the command line, which is how every one of these hooks invokes them: Ruff's
   `respect-gitignore` (default `true`) does not reach an explicitly passed path even under
   `--force-exclude`, and Biome honors an ignored explicit path only when the consumer enables
   `vcs.useIgnoreFile` (default off), so the hook has to decide. Verification record. Claim: as stated.
   Basis: <https://docs.astral.sh/ruff/settings/> (`respect-gitignore`, `force-exclude`),
   <https://biomejs.dev/reference/configuration/> (`vcs.useIgnoreFile`),
   <https://prettier.io/docs/ignore> (follows `.gitignore`), and runs of Ruff 0.16.7 and Biome 2.5.14 on
   an ignored `.work/` file passed explicitly. As of: 2026-09-28. Recheck: a formatter release that
   changes how an explicit path meets its ignore settings, or a hook that stops passing the path
   explicitly.
7. **Admit any file under `CLAUDE_PROJECT_DIR`; do not require git-work-tree membership.**
   `hook::read_file_path` accepts a file under the project root, outside the temp tree, whether or not the
   root is a repository, including when the root is home. Hooks fire only on files Claude itself edited or
   wrote, so the admitted set is bounded by the session's own actions. A membership requirement would
   silently turn formatting off at a legitimate project root that is not a repository. The failure modes a
   requirement would guard against are already covered: rule 5 handles the home-root false positive for
   repo-path detection, the temp-tree exclusion keeps the harness scratch tree out, and rule 6 fails toward
   acting when there is no repository, so this rule does the same. Membership applies only when
   `CLAUDE_PROJECT_DIR` is unset.

   Verification record. Claim: as stated. Basis: the `CLAUDE_PROJECT_DIR` prefix check and temp-tree
   exclusion in `hook::read_file_path_uncached_to` (`lib/hook-file-path.sh`), which `hook::read_file_path` calls,
   where the git-work-tree test sits only in the branch for an unset project dir, and rule 6's
   fail-toward-acting clause.
   Recheck: a format hook starts rewriting non-project files under a home root.

## The discipline

The rules prevent the classes already seen; the discipline prevents the next one. It has two halves, and
both are non-negotiable:

- **Every filed production false positive becomes a MUST-stay-quiet case in that hook's existing
  `*.test.sh`.** The co-located contract test *is* the fixture corpus. True-positive MUST-fire cases and
  false-positive MUST-stay-quiet cases live side by side and run in CI on any `plugins/guardrails/hooks/**`
  change. An over-fire that is fixed but not pinned by a committed stay-quiet case is left half-fixed. The
  next author can reopen it and nothing catches them.
- **Every fix lands repro-first.** The new stay-quiet case must *fail* against the unmodified hook
  (reproducing the over-fire) and pass after the fix. A stay-quiet assertion that is already green before the
  fix guards nothing. It only looks tested.

## Break-glass exceptions

A check that misses its precision bar stays on only as a break-glass exception, written inline
beside the check, carrying a reason, an expiry and a person's approval. An exception missing any of
the three does not count as one. Exceptions expire 90 days after the pull request that adds them
merges, unless the team sets another value. Each exception filed against a blocking check counts as
an effective false positive, so a blocking check that needs one does not meet the zero bar.

The one exception in force:

- **`skill-reference-verify`'s in-session `PostToolUse` hook** stays default-on below the advisory
  bar (under 10% false positives) at its measured 57% precision.
  - Reason: its remaining noise has one identified cause, the shape of argument it accepts, and the
    hook only advises: it exits 0 with `additionalContext`
    (`plugins/guardrails/hooks/skill-reference-verify.sh`, its closing `hook::ctx_flush PostToolUse`
    and `exit 0`).
  - Expiry: 2027-01-28, 90 days after #11243 recorded it (2026-10-30), unless the guard is
    re-measured on a corpus sweep first.
  - Approval: the owner's
    [2026-10-25 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6402548080);
    the break-glass rule is the
    [2026-10-26 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6420924529).
  - Scope: the advisory hook only. The same check also runs in guardrails' pre-PR
    `reference-verify` script, which fails the check (`plugins/guardrails/README.md`, the
    `skill-reference-verify` row); the exception does not cover that placement.

## Platform gap: `if` file rules on Windows

On Windows (Claude Code 2.1.285), an `Edit(...)` rule in a hook `if` does not match a Write tool
call at any path tested. `Write(...)` and `Edit(...)` rules each match absolute paths outside cwd
for their own tool. Permission rules differ: there, an `Edit` rule covers every built-in
file-editing tool. That looks like an upstream matching gap, not a marketplace defect, and it is
not fixed here (#3680).

Any hook whose matcher includes Write and must see every write (for example the guardrails
settings-write checkpoint, matcher `Write|Edit|NotebookEdit`) stays unconditioned. One `Edit(...)` gate
on that row would drop every Write silently.

- **Claim:** the gap is in Claude Code's `if` matcher, which this marketplace does not patch. It
  is recorded here, not reported upstream. A guard row whose matcher includes Write stays
  unconditioned, or splits into a gated row per tool after its own probe.
- **Basis:** the dated probe in `plugins/guardrails/README.md` (the paragraph starting "The
  registration carries no `if` filter") and #3680; for permission rules,
  [permissions § What `Read` and `Edit` rules cover](https://code.claude.com/docs/en/permissions#what-read-and-edit-rules-cover).
- **Recheck:** a Claude Code release note saying a hook `if` `Edit(...)` rule matches Write tool
  calls. Re-probe before adding an `if` gate to the settings-write-ask row.

## What this convention is not

- **Not a new harness.** There is no separate golden-fixture system to build or wire. The existing per-hook
  `*.test.sh` beside each hook is the corpus, and `guardrails-test-helpers.sh` is its shared assertion
  library. A standalone fixture harness was considered and rejected. It would duplicate the harness that
  already ships next to every hook.
- **Not true-positive tuning.** These rules narrow *false* positives without weakening detection; a change
  that also drops real catches is out of scope and must keep its MUST-fire cases green.
- **Not a substitute for the philosophy's hook posture.** Advisory-versus-blocking, fail-open-versus-closed,
  and prerequisite visibility are owned upstream in the plugin philosophy; this doc assumes them.

## Conformance

Fleet audits check that each `plugins/guardrails/hooks/**` change carries the discipline: a fix pins the
over-fire it closes as a repro-first stay-quiet case in the co-located test, and no rule above regresses. CI
runs every `*.test.sh` on any hooks change.

Existing adopters conform by carrying the rule their over-fire needed:

- `cli-flag-verify` buffers stdin through `hook::buffer_stdin` instead of reading `fd0` directly (rule 3).
- `block-noncanonical-commit` gates on the canonical `-F -` marker alone, dropping the `--trailer`
  conjunct its advisory predecessor required (rule 4).

### Rule 6 conformance: the eight format and lint hooks

The harness `if` filter cannot express "gitignored", so it narrows spawn cost only and
never stands in for the gate.

A row whose Verdict ends "reporting moves to pre-commit" reports per edit today; under
[check-placement](../check-placement/README.md) that reporting moves to a `pre-commit` entry on
changed lines, and rewrites stay in session from `if`-gated `PostToolUse` handlers while within
the in-session ceiling.

| Hook | Acts on the file by | Gate | Verdict |
| --- | --- | --- | --- |
| `markdown-format` | rewriting (`markdownlint-cli2 --fix`) and reporting | shared, `markdown_format_lint_gitignored` | conforms (#4671); local `file_is_gitignored` removed; reporting moves to pre-commit |
| `bash-format` | rewriting (shfmt) and reporting (ShellCheck) | shared, `bash_format_lint_gitignored` | conforms (#4671); reporting moves to pre-commit |
| `javascript-format` | rewriting and reporting (Biome) | shared, `javascript_format_lint_gitignored` | conforms (#4671); reporting moves to pre-commit |
| `eol-normalizer` | rewriting line endings | shared, `eol_normalizer_lint_gitignored`, checked only when a rewrite is planned | conforms (#4671); registers with no `if` filter because its matcher is every write |
| `go-format` | rewriting (goimports) | shared, `go_format_lint_gitignored` | conforms (#4671) |
| `powershell-format` | rewriting (Invoke-Formatter) and reporting (PSScriptAnalyzer) | shared, `powershell_format_lint_gitignored` | conforms (#4671); reporting moves to pre-commit |
| `python-format` | rewriting and reporting (Ruff) | shared, `python_format_lint_gitignored` | conforms (#4671); reporting moves to pre-commit |
| `actionlint` (`lint`) | reporting only | shared, `actionlint_lint_gitignored`; `hook::begin --no-membership`, `if`-bounded to `**/.github/workflows/*.y*ml` | conforms (#4671); lowest exposure, since it never rewrites and an ignored workflow file is rare; reporting moves to pre-commit |

The helpers live in `lib/hook-git.sh`, `lib/hook-file-path.sh`, and `lib/hook-path.sh`. The six hooks that use the snapshot and disclosure guard
(`bash-format`, `eol-normalizer`, `go-format`, `javascript-format`, `powershell-format`, `python-format`) also
carry `rewrite-guard.sh`. `actionlint` and `markdown-format` do not, because they never
call `hook::rewrite_guard_begin`.

The gitignore signal is kept separate from `hook-path.sh`'s temp-root helpers, which mark the host temp tree
for project membership, and from any operator allowlist on a security guard. `.gitignore` is the
repository's own statement of what is out of scope. Merging them would let a formatter-scope setting
widen a security exemption, so each stays its own list.

The shared harness and a worked exemplar that co-locates both MUST-fire and MUST-stay-quiet cases:

- Assertion library: [`guardrails-test-helpers.sh`](../../../plugins/guardrails/hooks/guardrails-test-helpers.sh)
- Exemplar test: [`hardcoded-path-check.test.sh`](../../../plugins/guardrails/hooks/hardcoded-path-check.test.sh)
