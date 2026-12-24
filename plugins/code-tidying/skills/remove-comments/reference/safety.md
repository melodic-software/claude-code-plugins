# Safety model: modes, gates, exclusions, staging

The risk being managed: every applied edit is a code change, and each kind of change has a
different strongest available proof that it preserved behavior. The gates below match the proof to
the change instead of demanding one proof (a test run) for all of them. A test run for everything
would leave the skill inert on any repository without a test suite, which is most of them, and it
is not the strongest proof for a deletion: a test suite samples behavior, while a token comparison
is exhaustive over the file.

## Contents

- [Mode ladder](#mode-ladder)
- [The gates, by what each can prove](#the-gates-by-what-each-can-prove)
- [The test net (tiers 2 and 3)](#the-test-net-tiers-2-and-3)
- [Exempt surfaces](#exempt-surfaces)
- [Outside-constraint keeps (`necessary`, shipped keep list)](#outside-constraint-keeps-necessary-shipped-keep-list)
- [ADR pointers](#adr-pointers)
- [Doc-comment limits](#doc-comment-limits)
- [Not exempt, but the highest-cost misclassification: route to class C](#not-exempt-but-the-highest-cost-misclassification-route-to-class-c)
- [Path exclusions](#path-exclusions)
- [Narrative staging: text is never silently destroyed](#narrative-staging-text-is-never-silently-destroyed)
- [Gotcha: rejected-alternative rationale reads exactly like residue](#gotcha-rejected-alternative-rationale-reads-exactly-like-residue)
- [Gotcha: the earn-its-keep bar is not a license for a sweep](#gotcha-the-earn-its-keep-bar-is-not-a-license-for-a-sweep)

## Mode ladder

| Mode | Class A | Class B | Class C |
|---|---|---|---|
| **`explanatory`** | Applied, each deletion certified by the tier-0 proof | Applied per the tier table below; otherwise proposed | Earn-its-keep triage; a criterion-2 failure is deleted behind the tier-0 proof, an over-budget comment rewritten; narrative staged before either |
| **`safe`** | Applied, same certification | Always proposed: no code-structure change is applied | Same triage, but **nothing class-C is applied**: a criterion-2 deletion and an over-budget rewrite are both proposed, with the narrative staged. Only class A deletes here |
| **`necessary`** | Applied, same certification | Dissolved when the tier's gate passes; otherwise deleted, narrative staged, with a reshape flag | Earn-its-keep is replaced by the floor and the resolved keep list (`SKILL.md`, Postures); every other class-C comment is staged and deleted behind the tier-0 proof, never rewritten |
| **`none`** | Applied, same certification | Deleted as a comment, no move attempted, narrative staged, with a reshape flag | Only the floor and public-API doc comments stay |
| **`report`** | Proposed | Proposed | Proposed. Nothing is applied in any class; the posture in effect decides which treatment each proposal names, and the run never asks a question |

A per-run token beats the standing posture, and `safe` beats a posture token. `report` overrides whether anything is applied and leaves
the rest of the row in effect to decide what is proposed. The class-C column is
the one to get right: the triage still runs in every mode and still returns a verdict, but a
verdict is not an application. `safe` narrowing class C to proposals is what makes "only class-A
deletions are applied" in the action router true rather than approximately true.

In **no mode** does the skill: apply an edit whose tier gate did not pass, touch the floor or an
excluded path, or delete text without a landing place (staging rule below).

## The gates, by what each can prove

| Tier | Edit | Gate | Why this proof and not another |
|---|---|---|---|
| **0** | Class-A deletion | `change-shape.py` verdict **COMMENT-ONLY** | The comment-stripped token sequence is identical, so no code token moved, and every code line reads the same once its comments are cut out, so no reindent or spacing change rides along. Exhaustive over the file; needs no tests, no build, no config |
| **0** | Deletion of a non-public Python module docstring, or the docstring of a function defined outside any class (top level or nested in a function), under `necessary` and `none` | verdict **DOCSTRING-ONLY**, and no other file in the repository names the function except as a direct call | With the docstrings cut out of both sides the token sequence is identical, and every docstring the edit kept is unchanged at its position. A class or method docstring is out of scope and reads CODE-CHANGED: calling a class returns an instance that carries its docstring, and passing the class reaches its methods'. The one value that changes is `__doc__`, so the verdict also refuses: the module docstring when the file holds a bare `__doc__` name (such as `ArgumentParser(description=__doc__)`, which leaves function docstrings in scope); a function's when it holds `name.__doc__` for that function; any docstring when it holds `name.__doc__` for a name owning no removed docstring, `__doc__` in any other token (`x.f.__doc__`, `f().__doc__`, a string) or `__dict__` in any token; an identifier `vars`, `help`, `getdoc`, `getmembers`, `__init_subclass__`, `pydoc` or `doctest`, other than as a keyword argument or parameter name such as argparse's `help=`; a docstring holding `>>>`; a decorated function; the function's name anywhere but its own def line or immediately before `(` (passed, assigned, stored, returned); and a removal that leaves a body empty. These are token checks over one file, not a proof that nothing reads the docstring; the repository search applies the owner-name rule to every other file |
| **1** | Rename Variable / Rename Field on a function-local identifier | verdict **RENAME-ONLY** under one consistent mapping, and the identifier is neither exported nor public | A shape claim: every differing token is an identifier under one injective old→new mapping, no old name survives at an unchanged position, and no new name was already in use in the file. It cannot see other files, reflection, or string-keyed access, so it earns application plus a flagged review line in the report, never silence |
| **2** | Additive local move: Extract Variable, Replace Magic Literal, Introduce Assertion, Slide Statements, Decompose Conditional, Replace Nested Conditional with Guard Clauses, Introduce Special Case | discovered test net, run before and after | These add tokens, so the token proof reports CODE-CHANGED by construction and cannot certify them. Only tests attest behavior preservation here |
| **3** | Interface-creating move: Extract Function, Change Function Declaration, Extract Class, Introduce Parameter Object, Move Statements into Function, Replace Inline Code with Function Call, Inline Function, Encode in a Type | discovered test net, and **always a proposal in a non-interactive run** | Creates or renames an interface other code depends on. Ousterhout (APOSD §9.8) and Anthropic's own overeagerness guidance both warn against automating exactly this; the test net is necessary, not sufficient |

`change-shape.py` is at `../../../scripts/change-shape.py` (relative to this file, never through
the `${CLAUDE_PLUGIN_ROOT}` token; pointer for where that token is substituted:
[Available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions))
and carries its verdict in
the exit code: 0 COMMENT-ONLY, 11 DOCSTRING-ONLY, 10 RENAME-ONLY, 20 CODE-CHANGED, 21 UNPROVABLE, 3 tooling
unavailable, **2 no grammar mapping for the file's extension, or no PowerShell host for a
`.ps1`/`.psm1` file** (or a usage error). Run it against
the file's content before and after each edit, and before the comment is deleted. Any verdict other
than the tier's required one reverts the edit and demotes the item to a proposal that quotes the
verdict, including which token kinds differed. UNPROVABLE (a parse error on either side) is a
revert, never a pass, and so is exit 2: an unmapped extension is an *unproven* edit, never a
tacit pass.

**Exit 2 is the common case on a mixed-language repository, not an edge case.** The shared
extension list `scripts/code-extensions.txt` and the shebangs in `scripts/code-shebang.ere` admit more
files than the provers read: `change-shape.py` and `commented-out-code.py` each map their own
extensions and no extensionless script. A file that neither maps reaches triage normally and then
has **no** applicable tier-0 or tier-1 proof, so every deletion and rename in it is a proposal.
Say so in the report rather than reporting those files as clean: a file nothing could prove is not
a file with nothing to fix.

**`.ps1` and `.psm1` prove through PowerShell's own parser, not a grammar.** `change-shape.py`
spawns `pwsh` once per verdict; the maintained tree-sitter PowerShell grammar is not used as a
backend (see [tooling.md](tooling.md), What no tool covers). Consequences worth knowing:

- `#Requires` and a line-1 shebang tokenize as comments and are kept as their own leaves, so
  deleting either reads CODE-CHANGED.
- A `#` inside a here-string is never a comment, because a here-string is one token.
- An expandable string (`"text $x here"`, and an expandable here-string) is also one token, but its
  interpolated variables are read out of it and compared as leaves of their own. A rename that
  updates the bare `$x` and misses the one inside the string reads CODE-CHANGED rather than passing
  as clean; a rename that updates both still reads CODE-CHANGED, because the string's own text
  moved. Expect tier-1 renames that touch interpolation to demote to proposals.
- A rename that changes scope (`$x` to `$global:x`, `$x` to `$env:PATH`) or touches a reserved
  variable (`$_`, `$null`, `$true`, `$HOME`, `$PID` and the rest) is CODE-CHANGED, not a rename.
  The reserved set is read out of a live runspace per run, not maintained in this repository.
- Variable names are case-insensitive, so `$Old` and `$old` are one name everywhere the proof
  reasons about names: respelling one is CODE-CHANGED rather than a rename, a rename onto `$New`
  collides with an existing `$new`, and a missed `$Old` reference still fails an `$old` rename.
- The residual caveat is the one the verdict has in every language: string-keyed access the tokens
  cannot see, here `Get-Variable -Name old`, `$PSBoundParameters['old']`, `Set-Variable old`.

With no `pwsh` on PATH the answer is exit **2**, an unproven edit.

When tree-sitter is unavailable (exit 3, UNAVAILABLE), no deletion or rename carries a proof, so
every one is a proposal. The same holds when `change-shape.sh` is missing or returns no verdict. A
pygments-level read still feeds the census and triage, and a grep-level read cannot tell a comment
from string data in a language with heredocs or block comments; neither reading applies an edit.
The gate binds every way of writing the file: a deletion made with `sed -i`, a redirect or a
script needs the same COMMENT-ONLY verdict as one made with an Edit call. Tier 1 without its proof
is tier 2.

Knobs move tiers without changing any gate: `apply_local_renames=false` makes tier 1 a proposal even
when RENAME-ONLY holds, and `safe` makes every tier above 0 a proposal. `necessary` and `none`
move in the other direction and still change no gate:
they widen which comments are triaged away, while every applied deletion carries COMMENT-ONLY (a
Python docstring's carries DOCSTRING-ONLY), every
applied rename carries RENAME-ONLY, tiers 2 and 3 keep their test net, and an UNPROVABLE file yields
proposals only. No knob applies an edit its tier's proof did not pass.

## The test net (tiers 2 and 3)

1. **Discover** a runnable test command for the touched code by the steps in the plugin's
   [ecosystem resolution](../../../reference/ecosystem-resolution.md). The skill ships no test
   command of its own: when none resolves, step 4 applies.
2. **Scope-check**: the discovered suite must plausibly exercise the touched code (same package/
   project/module). A repo-wide suite that cannot reach the touched file is not a net for it.
3. **Run before and after** the move. Red before the move → stop, report (the skill never fixes
   tests). Red after the move → revert the move, demote the item to a proposal.
4. **No discoverable command, or the run cannot execute** → class B is proposed, never applied. "Cannot
   execute" covers a suite that starts but does **not finish inside the tool's timeout**, not only a
   command that is missing or errors out: a net that cannot be run to completion attests nothing, so
   it counts as absent. Say so in the report with the measured time the run reached before it was
   cut off, so the reader can tell a timed-out suite from a missing one.

Lint and formatters are supplementary hygiene (run them if the repo has them wired). They never
open the apply path, because they cannot attest behavior preservation.

## Exempt surfaces

The floor in `SKILL.md`, most of the list below, is untouched under every posture. Above it, under
`necessary` the resolved keep list alone decides: the shipped list keeps public-API doc comments,
and a `comment_keep_list` path that leaves them out deletes them.
Public-API doc comments stay under `explanatory` and `none`, except that `none` proposes deleting
one that only restates its signature. Unit, sentinel and ordering annotations are exempt under
`explanatory` only: `none` deletes them with a reshape flag to a type, and so does `necessary`
unless the resolved keep list keeps them. The list:

- Public-API doc comments: a doc comment on a name that callers outside the repository use, or
  that a configured generator turns into external API documentation, an API schema, or published
  package help. The doc-comment entry of the shipped [keep-list.md](keep-list.md) says what counts
  and how to tell when it is unclear, under every posture; only a `comment_keep_list` path with its
  own entry changes it, and only under `necessary`. An exported name with no outside caller and no
  configured external doc or schema generator is not exempt: its doc comment takes the ordinary
  triage. The comment lint reads visibility and not callers, so a comment that passes the lint can
  still go here. Where the doc-comment form is a comment token, the token proof does not protect it;
  keeping it is this list's job. A language with no doc-comment form has no exempt surface here: a
  header block there is an ordinary comment and takes the ordinary triage. Doc text that a program
  reads (`__doc__`, printed help) is input to that program and stays like a machine-read directive
- Legal and license headers
- Machine-read directives: shebangs, lint pragmas (`# noqa`, `// eslint-disable`,
  `#pragma warning`), paired `region` markers, editor folds, encoding cookies. In PowerShell that also covers
  `#Requires`, a `<#PSScriptInfo ... #>` block, and the `# SIG # Begin signature block` run, whose
  bytes a signature is computed over. In any file it covers the version pin: the comment trailing
  a `uses:` or `ref:` line pinned to a full commit id (`uses: owner/action@<40-hex id> # v4.2.2`,
  `ref: <40-hex id> # v0.75.0`), decided by
  the line's shape, whatever the comment's wording
- **Repo-local machine-read markers**, discovered per run. See the section below. The universal
  pragmas above are the floor, not the list
- Units, ranges, boundary semantics, sentinel values, ownership and lifetime, thread-safety and
  ordering guarantees, **as an annotation on the adjacent declaration**: `# seconds`, `# -1 means
  unset`, `# caller owns the handle`. A comment naming what `-1` or `nullptr` means is a contract,
  not narration. A *sentence* about why a value was chosen or when a function must be called is not
  an annotation: it is class C, held to the earn-its-keep test, the budget, and the dials like any
  other comment
- Suppression justifications: the reason attached to a lint waiver, a cast-safety claim, or a
  narrowing assertion (`@SuppressWarnings("unchecked") // safe because …`). The waiver is a
  directive and the reason is what makes it reviewable. Removing either breaks the pair
- `TODO(#issue)` markers tracking real work

## Outside-constraint keeps (`necessary`, shipped keep list)

[keep-list.md](keep-list.md) holds the criteria; a `comment_keep_list` path replaces that list, and
its criteria decide instead. A cited outside constraint is not an exempt surface: `explanatory`
triages it like any class-C comment, `none` deletes it, and it is held to `class_c_max_lines`. The
test is who could remove the reason. If a change inside this repository could (a constant chosen
here, a helper's own quirk, an earlier decision), the comment is ordinary rationale and is staged
and deleted. A link to this repository's own tracker that narrates history is `ticket-pr-residue`
in `/code-tidying:remove-comments audit`, and it goes. A comment that names a workaround, with a
link or without, is staged and deleted, and step 7 lists it as open root-cause work, unless it is a
`TODO(#issue)` marker.

## ADR pointers

An ADR pointer is a one-line comment that names one of this repository's decision records and
restates none of its reason (`# See docs/adr/0042`). It is not an exempt surface. `necessary` and
`none` delete it: the record is inside the codebase. `explanatory` keeps it because it
passes criterion 2 ([triage.md](triage.md)): the record it names is where the reasoning lives, so
finding that record is no ground for deletion. A pointer whose record is missing
is class A in every posture. A comment that adds the record's reason to the pointer is ordinary
rationale and is staged and deleted like any other.

## Doc-comment limits

`doc_scope` and `doc_max_lines` say which doc comments may stay and how long one may be. The settings
line prints both, from the team file and the org baseline only; no personal or per-run value changes
them. Under `necessary` and `none` they win over the exempt list above and over the keep list, so the
pass deletes what the comment lint would report; under `explanatory` the lint does not run and they do
not apply. An unset `doc_scope` is `all` and an unset `doc_max_lines` is no limit: the exempt list then
decides alone.

- `doc_scope: public`: a doc comment stays only on a name that code outside the repository can reach
  or that a tool turns into docs or help, such as an exported PowerShell function's. Code in a test
  folder has no such reader.
  Pointer: [what stays in each language](https://github.com/melodic-software/standards/blob/main/components/comment-policy/README.md#doc-comments).
- `doc_scope: none`: no doc comment stays.
- `doc_max_lines`: a longer doc comment that may stay is cut to that many lines of text, its first
  sentence kept and the rest staged. Markers, XML tags, help keywords and
  the lines on a parameter, a result, an error or an example are not lines of text. A cut in a doc
  comment that is a comment token is made behind COMMENT-ONLY. A cut in a Python docstring is always
  a proposal: DOCSTRING-ONLY proves a removal, not new text.
- Text a program reads stays at any scope and length: a docstring the file prints through `__doc__` or
  that a command-line library shows, the help of a PowerShell script that runs commands, and JSDoc
  types that a type checker reads.

A doc comment that goes is deleted behind its usual proof. Making the name public, turning the text
into an ordinary comment, or joining its lines into longer ones is not a fix.

## Not exempt, but the highest-cost misclassification: route to class C

These three are **not** on the list above, and the distinction is deliberate. They are not
machine-read, not legal, and not a contract another tool consumes; they are prose that a reader
needs, which makes them class C, subject to the earn-its-keep test and the line budget like any
other class-C comment, not exempt from them.

- **Negative information**: what the code deliberately does not do, and why an alternative was
  rejected. This class has no referent in the adjacent code, which gives it the same surface
  signature as a stale comment. It is the tool's most likely false positive. See the gotcha below
- **Operational information**: how this component fits the wider system. By construction it cannot
  live in the code of an encapsulated unit without breaking that encapsulation
- Rejected-alternative rationale, the narrative form of the first bullet

**What "route to class C" buys them**, and what it does not. Each passes criterion 1 automatically:
none of it is expressible in a name, a type, or an assertion, so no class-B move applies and a
class-A deletion is never correct. Criteria 2 and 3 still bind. A rejected alternative recorded
nowhere else is load-bearing and is kept. The same rationale already in the commit that made the
change, an ADR, or a linked issue fails criterion 2. Twelve lines of narrative about three
alternatives exceeds the budget and is *rewritten* to the durable constraint with the narrative
staged, which is exactly what the skill's own eval 13 asserts.

Treating the whole category as untouchable instead would contradict that eval, and would contradict
the class-C test in [triage.md](triage.md), which the skill body applies to precisely this content.
The discriminator the design uses is the **budget, not the category**.

Because this class is the likeliest false positive, its evidence bar is raised rather than lowered:
a criterion-2 failure here needs the alternative recorded *somewhere a reader would actually reach*,
such as a commit message, an ADR, or a linked issue, and "it is probably in the history" is not
that. Under `explanatory`, where a repository pairs such a comment with a regression test, the
comment is half of a two-part record and is kept; see the gotcha below.

### Repo-local machine-read markers: discover, never assume

A marker that a repo's own gates read is compiler input wearing the costume of prose.
`# silent-skip-ok: output discarded by design` reads exactly like a comment a triage pass would
delete, and deleting it turns a sanctioned quiet skip into a gate failure. A fixed list of
universal pragmas does not catch this class, because these markers are invented per repository.

Discover them at scope time, before triage:

1. Grep the target repo for comment-borne markers its own tooling consumes. Look in CI workflows,
   `scripts/`, git hooks, and lint/gate configuration for string literals matched against comment
   text. Marker names usually end in one of `-ok`, `-ignore`, `-allow`, `-skip`, `-disable`, and
   appear in `#`- or `//`-prefixed context. Search for those suffixes as literal text; keep the
   pattern POSIX-portable, since a GNU-only word boundary fails on BSD userland.
2. **Search the whole repository, not only the gate directory.** A marker is frequently read by
   more than the script that defines it.
3. **Treat a marker inside a plugin's or package's own test fixtures as live, not as an example.**
   Fixtures are how gates prove they still work; stripping them breaks the gate's own tests.
4. Add every marker family found to the exempt set for that run, and name them in the report so
   the reader can see what was protected and why.

**A single-form grep is not a search, and here a false negative deletes code.** Discovery failing
to find a marker is not the same as the marker not existing, but this step treats the two
identically unless you widen the query: a name can wrap across a line break in the gate that
documents it, be built by concatenation, differ in case or hyphenation, or be held in a variable
the matcher interpolates. Vary the form before concluding absence: hyphenated and underscored,
singular and plural, the bare suffix on its own, and the enclosing helper's name as well as the
marker's. Prefer finding the code that does the matching (the `grep`, `case`, or regex literal a
gate runs against comment text) over guessing the marker's spelling, because the matcher is
findable even when the marker's name is not.

Absence of a finding is a result, and it is the weakest result this step produces: report "no
repo-local markers discovered" rather than staying silent, so a reader can tell discovery ran from
discovery finding nothing. In an unfamiliar repository with gates the run could not enumerate,
treat an unexplained comment near a guard, an early `exit 0`, or a lint waiver as class C by
default rather than betting deletion on a clean discovery pass.

## Path exclusions

The canonical baseline is the plugin's standard tier, tidy's
[exclusions reference](../../tidy/reference/exclusions.md), GLOBAL HARD
list: the whole `.claude/**` tree plus any script wired as a hook command **anywhere**, wherever the
script itself lives, which includes `.claude/settings.json` and `.claude/settings.local.json`, a
plugin's `hooks/hooks.json`, and a skill's or agent's frontmatter `hooks` block; other agents'
config bundles, `.github/workflows/**` and CI surface, git-hook manager config, cross-ecosystem
lint/style config. Consumer-declared
protections in the target repo's `CLAUDE.md`/rules extend the list. Excluded paths are dropped at
scoping time; they never reach triage.

Every one of those path entries is overridable, through the three channels that reference's section
4 defines: the `override` argument for one run's target, a root-relative glob in the target repo's
tracked `.claude/code-tidying/exclusion-overrides.md`, or the `hard_exclusions: advisory` userConfig
posture. Precedence per path is argument, then repository file, then userConfig, then enforced. A
lifted path is triaged like any other file and is named in the run's report beside the channel that
lifted it. Overriding reaches paths only: the behavioral guards, the work-tracking entries, and the
SELF-UPDATE EXTRA HARD list are not path lists and no channel touches them. The gates in this file
are unchanged on a lifted path, so a language `change-shape.py` cannot parse yields proposals rather
than applied deletions, whatever lifted it.

## Narrative staging: text is never silently destroyed

When a removal takes real prose with it (a justification narrative, a why that routes to version
control), the run's report stages that text **before the deletion is final**:

```text
Proposed commit-message body (staged from removed comments):

  <file>:<line>: <the narrative, condensed but information-complete>
```

Hand the block to `/source-control:commit`, invoked via the Skill tool, when committing the tidied
diff, or fold it into the
PR description or an ADR when the repo keeps them. For explicit-target runs on already-committed
code, note in the report that the narrative belongs with the *next* commit touching that code,
or keep the comment if no vehicle exists (staging with no landing place is not a deletion
license).

`--notes <path>` gives the block a second home: the run appends it to that file as well as
reporting it. Refuse a symlink first: `git ls-files --error-unmatch <path>` reads the index entry
for the path it is given, so an untracked link pointing at a tracked file passes that check while
the append lands on the tracked target. Then the path must be untracked or outside the repository;
a tracked or symlinked path is refused and the run continues with the report as the only vehicle. The block carries an `Intentional-removal:` line only where the target
repository's own gate scripts or CI read that trailer, since elsewhere it is a line no tool will
ever match. Under `none` and `necessary` the block carries more than usual: a class-B comment's
information can land there rather than in code, so a thin staged block there is a defect, not a
clean run.

## Gotcha: rejected-alternative rationale reads exactly like residue

The highest-cost misclassification this skill can make is deleting a comment that records why an
approach was **not** taken. Two live examples from this marketplace's own hook tree:

- A guard's header explaining that `git branch -D` is deliberately left unblocked because the
  branch is reflog-recoverable.
- A dispatcher's header explaining why a helper is deliberately not named `dirname`, because a
  function of that name would shadow the real command for every sourced guard.

Neither has a referent in the adjacent code, because the whole content of the claim is an absence.
A classifier keyed on "does this restate the code?" sees the same surface as a stale comment and
scores both as class A. It is wrong in one of those two cases, and the failure is silent: the next
author reintroduces the bug the comment existed to prevent.

Where a repo pairs such a comment with a regression test, `explanatory` keeps the comment.
`necessary` and `none` delete it: the test holds the rule, and it fails when the next author breaks
it. A test that reads the comment's text makes it a repo-local marker, which the floor keeps.

Test to apply: if a comment asserts something about code that is **not present**, it is class C by
default. Class-A deletion requires the comment to be redundant with code that is present.

## Gotcha: the earn-its-keep bar is not a license for a sweep

The empirical record does not support a blanket policy in either direction. An eye-tracking study
of comment effects on program comprehension (Abdelsalam et al., *Empirical Software Engineering*)
measured outcomes ranging from a 30% decrease to a 34% increase in performance depending on the
snippet, with no population-level effect. Comments help and hurt per-comment, not per-corpus.

Ousterhout's asymmetry is the operating reason for the conservative tie-break: *"For me the cost
of missing comments is easily 10-100x the cost of incorrect comments."* Under that asymmetry
a removal tool optimizes the cheap failure mode and worsens the expensive one, so under
`explanatory`, **when uncertain, keep or propose** is a doctrine requirement rather than timidity.
`necessary` and `none` decide doubt the other way ([keep-list.md](keep-list.md)) and pay for it with
the test, type or lint check that holds a deleted rule.
