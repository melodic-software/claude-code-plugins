# Handoff document structure + full-path write procedure

Reference consulted while writing a full-path handoff (delivery-decision logic, meaning the STOP
gate, the launch gates, and the outcome lines or exit checklists, stays in the citing skill's
`SKILL.md`; path choice and destination resolution live in the sibling `save-point.md` engine doc).

Reader is a session with no prior context. It will act on this file. Be specific. A vague handoff
costs the next session a re-investigation, which is the cost this document exists to avoid.

**Shape 5.** A handoff written by this procedure is the shape `new` writes by default,
`handoff_shape: 5`: a handoff file plus one archive file per hop
([Shape 3](#shape-3-handoff-file-and-per-hop-archive), with the order and moves of
[Shape 4](#shape-4) and the Reminders of [Shape 5](reminders.md#shape-5-reminders)). Shape-2, shape-3 and
shape-4 files ([Body sections (shape 2)](handoff-body-sections.md#body-sections-shape-2)) still validate and read
unchanged, and their chain's next hop writes shape 5. Every
deterministic field is written by the engine script
`${CLAUDE_PLUGIN_ROOT}/scripts/save_point.py` (`new` writes the skeleton, `fill` replaces its
slots from one JSON object, `validate` gates it, `emit` prints its resume prompt); the model
supplies only the reasoning slots the skeleton leaves as
`<!-- FILL: <name> — <instruction> -->`, as the values in that object. The write procedure below
is the one path that produces a handoff file. Files written before shape 2 (no `handoff_shape`
key) are shape 1: read normally, tolerated by the validator with one WARN, and never rewritten.

## Contents

- [Shape 3: handoff file and per-hop archive](#shape-3-handoff-file-and-per-hop-archive)
  - [Shape 4](#shape-4)
    - [Role chains: the standing-rules file](#role-chains-the-standing-rules-file)
    - [The retired-entries index](#the-retired-entries-index)
  - [Shape 5: Reminders](#shape-5-reminders)
- [How this document is referenced elsewhere](#how-this-document-is-referenced-elsewhere)
- [Full-path write procedure](#full-path-write-procedure)
  - [Frontmatter shape 5](#frontmatter-shape-5)
  - [Frontmatter shape 2](#frontmatter-shape-2)
  - [Chain continuity, same task only](#chain-continuity-same-task-only)
  - [Legacy predecessors and unfinished skeletons](#legacy-predecessors-and-unfinished-skeletons)

Companion reference ([`handoff-body-sections.md`](handoff-body-sections.md)):

- [Body sections (shape 2)](handoff-body-sections.md#body-sections-shape-2): cumulative sections and provenance tags, all 17 ordered body sections (`Original goal` through `Resume prompt`), TaskList format, `Environment to re-establish`, and [New-session launch](handoff-body-sections.md#new-session-launch)

## Shape 3: handoff file and per-hop archive

A shape-3 handoff is two files. The **handoff file** is what a resume reads: a direct child of the
handoffs directory, named and discovered like every other handoff. The **archive file**,
`handoffs/archive/<chain-root-stem>/h<N>-<session8>.md`, is what this hop moved out of the handoff
file: `new` writes it once, with every predecessor section the handoff file does not carry, verbatim.
No reader globs the archive; a handoff file names the archive section a question needs, and one
targeted read (a search or a section read of one archive file) answers it. An archive file is
append-only. Before validating, content this hop writes but the handoff file cannot hold may be
appended to this hop's own file; content from earlier hops is already in their files. After
emit, only `save_point.py amend` changes the tip hop's pair: it appends each replaced section and
each retired entry to the archive file under `## Amended …` and the retire headings, and never edits
what is there. An earlier hop's file is never edited.

The sections and their order are the file's `ShapeSpec` in
`${CLAUDE_PLUGIN_ROOT}/scripts/handoff_chain.py`. `new` writes them in that order, each slot's
instruction says what the section holds, and `validate` fails any other order. The carry
mechanics are the script's too: `new` copies the goal, rules, preferences, questions, decisions
and direction trail off disk, folds old trail lines behind a pointer, and names each id floor in
its slot; `retire` writes the listing and its pointer; `validate` fails a carried entry that
changed or left any other way, and names the fix.

What the writer owns, since no script can judge it:

- **Rules are current, not historical.** A changed rule is rewritten in place under its id, its
  new text verbatim; one that no longer binds leaves through `retire`. A rule never leaves to meet
  the size cap.
- **A preference leaves once its instruction file holds it.** A rule that binds beyond this
  chain's goal stays under Standing preferences, marked pending promotion, until the instruction
  file it belongs in carries it; then it leaves through `retire` with the reason `promoted to
  <instruction file>`, and the handoff file keeps only the pointer under Review before you continue.
  Auto memory is not a destination; an edit to the user's own instruction files goes through the
  owner.
- **No live GitHub fact.** Issue, PR, check and review state goes stale between hops. The handoff
  file lists the re-read command instead, taken from the source-control plugin's surface (for a
  pull request, `/source-control:pull-request` names its status read); `validate` warns on a
  state claim it recognizes. A terminal state (closed, merged, reverted) does not go stale, so
  it draws no warning; "not merged" still does.
- **Never shorten what binds to meet the size cap.** Fitting is `fill`'s on shape 4 and 5. When binding
  content alone is over the cap, the answer is a relevance call, never a cut.
- **Keep by relevance; retire with a reason.** Relevance is the writer's call. An amendment,
  direction-change line, question or decision that is superseded, answered or done may leave the
  handoff file; every amendment that still binds stays. An amendment unit with any clause still
  binding stays whole, or that clause is first written as a rule `[R<n>]` and the unit retired
  `codified in [R<n>]`; a unit is never split. Retire through the `retire` list of `fill` (before
  emit) or `amend` (after), never by deleting lines; each slot's instruction names the ref form for
  its section.
- **A carried entry keeps its text or says why not.** Rewrite one in place only when its
  substance changed, ending it `Rewritten h<N>: <why>` for this hop `N`; never shorten one to save
  bytes.

- **A security or design decision carries its rationale.** Tag it after its id and end it with
  `buys:`, `surface:` and `cost:`, in the form the decisions slot gives; `validate` fails a tagged
  entry missing a field, naming the fix, and an untagged entry needs none. Tagging a carried
  decision or updating its `cost:` changes its text, so it ends `Rewritten h<N>: <why>`. A resumed
  session reads the three fields before building on the decision (`/session-flow:reanchor`).

**From shape 2.** The first archive file of a shape-2 chain, written by its first shape-4 hop (or a
shape-3 hop written earlier), reads the predecessor as usual: its
cumulative sections, every Prior-sessions row and its other sections land in that hop's file
verbatim, and `new` replaces the `Opening ask: see <root>` pointer with the root's own verbatim
ask. The writer then states the rules still in force under Current rules, with ids, reading the
predecessor's Constraints in the archive file, and writes the direction trail so far. Hop numbers
count from the chain root, shape-1 and shape-2 hops included; archive files start at that first
archive-file hop (`archive_from`).

### Shape 4

A shape-4 file (`handoff_shape: 4`) has the same frontmatter, archive files and id rules as shape 3,
with its sections in another order: binding sections stay whole in the handoff file, and movable ones
may move to this hop's file (the shape-4 `ShapeSpec` marks which). Shape 5 keeps all of it. Bare
`new` writes shape 5, the default, and continues a shape-4 chain as shape 5. Its stderr
`budget:` line gives the bytes left for the written slots and each size-classed slot's budget:
write the slots to it. `fill` does the rest (fit, moves with pointers, the slot-size refusal) and
prints the verdict and the rails.

- **A history pointer** in Review before you continue uses the form of `fill`'s move pointer,
  `archive/<chain-stem>/h<k>-<session8>.md#<heading>`, naming an exact archive file and section;
  `validate` fails one whose file or heading is not on disk.

#### Role chains: the standing-rules file

A role chain is a long-running session for an ongoing role, such as a monitor, whose rules and
decisions outgrow the handoff file. Start one with `new --standing-rules`; every later hop keeps
it, flag or not, because `new` reads the predecessor's `standing_rules` key. Its handoff file
holds what the next action needs and one pointer line for each body that lives elsewhere, so it
fits one Read page. The rules sit in a gitignored file rather than a committed per-role
instruction file, which would publish role rules in a public repository.

- **Where the rules and decisions live.** `fill` moves Current rules, Standing preferences and
  Decisions in force into `standing-rules/<chain-root-stem>.md`, one file per chain in a folder
  beside the handoff files, so it is gitignored with the rest of the memory tier. It stays out of
  `archive/`, whose files never change once written, because every hop rewrites it; and out of
  the handoffs folder itself, so the direct-child `*-handoff-*.md` listing never matches it. Each
  section stays in its usual place in the handoff file as one line,
  `- Standing rules: standing-rules/<chain-root-stem>.md#<section>`. The binding order and
  the entry mechanics (ids, rewrite in place, `retire`) do not change: a decision leaves only
  through `retire`, listed with its reason under `## Retired decisions` in the archive file. A
  handoff file that still holds Decisions in force inline validates; its next `fill` moves them.
- **Chains started before the move.** A hop whose `standing_rules` key names the old path,
  `archive/<chain-root-stem>/standing-rules.md`, still validates and reads from it, and `amend`
  edits it there. The chain's next hop writes the new path and leaves the old file as it was.
- **How a resume loads them.** The directive reads
  `Read @<standing-rules file> then @<handoff file>, …`, so the rules and decisions load before
  the handoff file. A standing-rules file over one Read page makes the directive say to page it.
- **History.** Each hop's `fill` rewrites the file, and `new` copies the predecessor's rules and
  decisions into the new archive file as usual. `validate` therefore reads an older handoff
  file's entries from its successor's archive file, and fails a rule or decision that leaves the
  file without a retirement, as in the handoff file. `read --section`, `chain` and other readers
  that follow a pointer read the file as it is now, the tip's entries.
- **Changing entries after emit.** `amend` reads the file, applies `sections` and `retire` to
  the entries there, and writes the file, the archive file and the handoff file together.
- **No forks.** One file serves one line of hops, so `fill` and `amend` refuse a hop when another
  session's handoff follows the same predecessor. A retry by the same session is not a fork.

#### The retired-entries index

A role chain's `- Retired entries: <archive file> § <heading>` lines live in one index,
`archive/<chain-root-stem>/retired-index.md`, beside the chain's archive files. Review before you
continue holds one line in their place,
`- Retired entries index: archive/<chain-root-stem>/retired-index.md`; read the index, then the
archive file it names, only when an earlier entry's history matters.

- **Writing.** `fill` and `amend` move every retire pointer out of Review before you continue
  into the index: the lines already there first, each new one appended once, none removed. `new`
  copies the predecessor's index lines into its Review section and its archive file, and `fill`
  collapses them again.
- **Validation.** `validate` reads the index with Review before you continue: each heading this
  hop retired under is named there, and every pointer the predecessor held, in its handoff file or
  in the copy of its index in this hop's file, is still in one of the two. A missing index fails.
- **Ordinary chains.** A chain without `standing_rules` keeps its pointers in Review before you
  continue, as below.

### Shape 5: Reminders

Shape 5 is shape 4 with `## Reminders` in the place of `## Pending commands`: entry shape, actors, triggers, due and retire rules are in [`reminders.md`](reminders.md#shape-5-reminders).

## How this document is referenced elsewhere

The emitted resume directive points at the handoff file and names exactly one section, `Original
goal`, by name and never by number, because its alignment clause has to say what the resuming
session confirms; `/session-flow:keep-going`, `/session-flow:reanchor`, and the handoff goal rule
in `save-point.md`, whose enforcement is `save_point.py validate` rather than a checklist step, name
that same section for the same reason. Renaming §1 therefore requires an edit to those surfaces.
Three more sections are read by name: `## Resume prompt` by `save_point.py emit`,
`/session-flow:find-handoff` rung 1, and `/session-flow:continue-in-background`; `## This session`
and `## Prior sessions` by `save_point.py new` when it builds the successor's table. Renaming or
reordering any of those four requires a coordinated change of the script and those consumers;
renaming or reordering the rest still requires none, and no change here orphans handoffs already
written to disk (shape-1 files are never rewritten).

Consumers cite this section list rather than restating it. A copy of the list in another file
drifts silently.

**Readers go through the script.** A section is read by name with
`python3 "${CLAUDE_PLUGIN_ROOT}/scripts/save_point.py" read <file> --section "<name>"`, which
follows a move to the archive file, and a chain is walked with `save_point.py chain <file> --json`:
every handoff file the walk reaches (a missing or unreadable one is a link with that status, not an
error), and every hop's date, session id, Direction changes, This session and Observations, read
from the next hop's file when a handoff file is gone. Neither reads by position, so shapes 2 to 5
read alike, and both exit 3 on a shape newer than the script knows. What each reader uses:

| Skill | Reads |
|---|---|
| retro | `parse_transcript.py --chain-from`'s `handoff_journey`; without it, `chain --json`; any other section through `read` |
| orient | `chain --json` for the timeline; `read` for Prior sessions and each section the briefing uses |
| find-handoff | `emit` for Resume prompt; `read` for any section the operator asks about |
| reanchor | `chain --json` for the links; `validate` per link of shape 3 or later; `read` for Original goal on a shape-1 or shape-2 link or when `validate` cannot run, and for each section holding a premise |
| continue-in-background | `validate` before launch; `read` for Environment to re-establish and Remaining actions, in order |

**A broken link.** When `new --previous` finds its predecessor missing or unreadable, it writes
the handoff anyway, names the file as `previous_handoff` with `previous_status: missing` or
`unreadable`, and gives Prior sessions one row naming it; `validate` warns and skips the checks
against it.

**UNVERIFIED names its settle.** In a file stamped `checks: 3` or higher, every `UNVERIFIED` mark
in a section the session wrote ends its line with `(settle: <command or URL>)`, the command or
source that settles it; `validate` fails one that does not. Prior sessions and Resume prompt are
exempt.

## Full-path write procedure

Write the file into the handoff location (`save-point.md` "Where save-points live"). The
procedure, for the shape `new` writes by default, shape 5, is: resolve the memory root, run the
existing guards, run `new`, write the slots JSON to the `budget:` line `new` printed, and run
`fill`, which validates the file and prints the verdict and the rails. Every step that needs no judgment is the
script's; the model supplies only the values for the `<!-- FILL: … -->` slots, and `fill` applies
all of them in one write, so an interrupt mid-batch cannot leave a partly filled skeleton. The
Edit tool is the repair path after a FAIL line, not a step of the procedure.

```bash
TOPIC=<short-kebab-topic>                  # e.g. plan-rev2, retry-loop, post-merge

# 1. Memory root — never assume the literal .work. DECLARED_MEMORY_DIR is a root
#    you inferred from CLAUDE.md / .claude/rules, or empty.
MEMORY_ROOT="${DECLARED_MEMORY_DIR:-.work}"

# 2. Refuse a memory root at/above the repo root before the self-ignore guard can
#    touch the consumer's root .gitignore.
memory_root_is_repo_root() {
  local raw="${1//\\//}" segment
  local -a segments=() stack=()
  IFS='/' read -r -a segments <<< "$raw"
  for segment in "${segments[@]}"; do
    case "$segment" in
      '' | .) ;;
      ..)
        ((${#stack[@]} > 0)) || return 0 # at or above the repo root is invalid
        unset 'stack[${#stack[@]}-1]'
        ;;
      *) stack+=("$segment") ;;
    esac
  done
  ((${#stack[@]} == 0))
}
REPO_ROOT=$(git rev-parse --show-toplevel)
MEMORY_ROOT_COMPARE="${MEMORY_ROOT//\\//}"
if memory_root_is_repo_root "$MEMORY_ROOT" ||
  [[ "${MEMORY_ROOT_COMPARE%/}" == "${REPO_ROOT%/}" ]]; then
  echo "Invalid memory_dir: must resolve to a dedicated directory below the repository root" >&2
  exit 1
fi

DIR="$MEMORY_ROOT/handoffs"                # resolved per save-point.md "Where save-points live"

# 3. Self-ignore guard (new location only; the session's FIRST memory-tier write —
#    skip when already verified this session): the resolved memory root must
#    gitignore itself. `new` re-verifies this and refuses without it; it never
#    writes the file itself, so this step is the only place the guard is created.
mkdir -p "$DIR"
if [[ "$DIR" == "$MEMORY_ROOT"/* ]] && ! grep -qx '\*' "$MEMORY_ROOT/.gitignore" 2>/dev/null; then
  echo "self-ignore guard missing: $MEMORY_ROOT/.gitignore"
fi
#    On that line, and only then, write the guard with a tool, never a shell
#    redirect: the Write tool creates an absent file holding the single line `*`;
#    the Edit tool adds a `*` line to an existing file that lacks one. Announce
#    the write to the user. No line printed → the guard holds; write nothing.

# 4. Interpreter ladder (the retro skill's form): Python 3.10+, stdlib only.
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 \
     && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' 2>/dev/null; then
    PY="$c"; break
  fi
done
# PY empty → the Python-absent fallback (below); never a silent skip.

# 5. Skeleton. Exactly one of --previous / --no-previous (see "Chain continuity").
#    `new` reads CLAUDE_CODE_SESSION_ID itself and prints the file's absolute
#    forward-slash path: reuse THAT string for every later step (fill, validate,
#    emit, the directive); never recompute the path in bash. On stderr it prints
#    the `budget:` line the slot values are written to. When the invocation
#    carried purpose text, add --purpose "$PURPOSE" (save-point.md, "The purpose
#    argument tailors emphasis only"). The first hop of a role chain adds
#    --standing-rules ("Role chains: the standing-rules file"); later hops need not.
SAVE_POINT="${CLAUDE_PLUGIN_ROOT}/scripts/save_point.py"
FILE=$("$PY" -X utf8 "$SAVE_POINT" new --topic "$TOPIC" --memory-dir "$MEMORY_ROOT" --no-previous)
#   or, continuing a prior handoff's task:
# FILE=$("$PY" -X utf8 "$SAVE_POINT" new --topic "$TOPIC" --memory-dir "$MEMORY_ROOT" \
#          --previous "$DIR/<prior>-handoff-<topic>.md")

# 6. Slot values, then one fill. Read the slot names out of $FILE itself: the set
#    is branch-dependent (goal, intent, vision, opening-ask and the bare rules
#    and preferences slots only on a first hop; goal-new and the <section>-new
#    slots only after a predecessor of shape 3 or later),
#    so a remembered template hits fill's unknown-key refusal. Write ONE JSON
#    object keyed by those names, every value a string; a multi-line value is one
#    string with escaped newlines ("First headline\nSecond headline"), which the
#    next slot and the rules and trail slots need. Leave an optional slot out
#    (goal-first, goal-after, below-rail, goal-new, <section>-new) and fill deletes its line. For a
#    closing handoff the next value is exactly "Next: none (closed)", which fill
#    puts on the line above before deleting the slot line.
SLOTS="${FILE%.md}.slots.json"             # beside the handoff, same stem
#    Write $SLOTS with the Write tool, then apply every slot in a single write:
"$PY" -X utf8 "$SAVE_POINT" fill "$FILE" --slots "$SLOTS"
#    A refusal names what to change; change it and re-run the same fill.
# 7. fill printed the verdict, then the rails. PASS or WARN: paste those rails
#    verbatim. FAIL: fix what its lines name with the Edit tool, then re-run
#    validate and paste emit's output (save-point-resume.md "Full path only").
```

`new` exits 0 and prints the path it wrote; 1 when it refuses, with the reason on stderr (for
example memory root at or above the repo root, self-ignore guard missing, no session UUID, a
non-UUID or bridge-shaped id, a predecessor it cannot continue, target already exists); 2 on
usage (for example neither or both predecessor flags). A
missing or unreadable `--previous` file with a handoff file name is no refusal ("A broken link"
above). It never overwrites. A refusal for a missing or non-UUID session
id routes the
save-point to the prompt-only path with that reason stated (`save-point.md` "Choosing the path");
every other refusal names its fix.

**No project root** (step 2's `git rev-parse --show-toplevel` fails): the procedure takes the
no-project-root branch. Interactive, ask for a
location and pass it as `--memory-dir`. Non-interactive, skip steps 1 to 3 and run `new` with no
`--memory-dir`: outside a git work tree it resolves `<plugin data>/artifacts` itself, from
`CLAUDE_PLUGIN_DATA` when that value names session-flow and otherwise from its own installed cache
path (the record below says why; another plugin's SessionStart hook can export its own data dir
under that name into every Bash call, so a value naming any other plugin is ignored). The self-ignore guard still binds there. The
first refusal names the exact `.gitignore` path to create; create it with the single line `*`,
announce the write, and re-run. When neither source gives a data dir (a `--plugin-dir` or source
checkout run), `new` refuses and asks for an explicit `--memory-dir`.

**Verification record: plugin data dir.**

- **Our decision.** We treat the plugin data dir as keyed to the plugin identifier and nothing else
  (no project, checkout or session), and we rely only on the substitution the page documents: a
  SKILL.md body writes the plain `${CLAUDE_PLUGIN_DATA}` token, and a script run through Bash
  resolves the dir with `plugin_paths.py` `data_root` as the paragraph above describes, never with a
  `${CLAUDE_PLUGIN_DATA:-default}` form.
- **Pointer**: [Plugin manifest reference § Environment variables](https://code.claude.com/docs/en/plugins/manifest-reference#environment-variables)
  and [§ Where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves),
  for the data-dir layout and which processes receive the variable.

Every `fill` refusal names the slot or key and leaves the target byte-identical, so the fix is the
JSON and a re-run of the same `fill`, never a hand-edit; nothing is half-applied.

**Python-absent fallback.** When the ladder finds no Python 3.10+, say so in one line
(`validator unavailable: no python3/python on PATH`), write the file by hand from this document:
after a shape-3, shape-4 or shape-5 predecessor, a shape-5 handoff file (the frontmatter below with
`handoff_shape: 5` and the `checks:` value `CHECKS` names in `save_point.py`, then the sections
in the table below, in order) and its archive file holding the predecessor's sections other than
Original goal and Resume prompt, copied with the Read and Write tools, never retyped; otherwise a
shape-2 file (the 17 headings of [Body sections (shape 2)](handoff-body-sections.md#body-sections-shape-2), in order).
Both end in the `## Resume prompt` section in the engine doc's full-path form. Nothing moves on
this path: every section stays in the handoff file. Mark the outcome line
or checklist box `validate: SKIPPED (no interpreter)`, and still emit the rails from the file's
`## Resume prompt` section. Never a shape-1 file, never a silent skip. This path is unchanged by `fill`: with no
interpreter there is no `fill` either, so the hand-written file needs no slots JSON.

| # | Section | Holds |
|---|---|---|
| 1 | Original goal | the goal quote, the owner's intent and vision, dated amendments and the opening ask, verbatim; copied off disk each hop, a new amendment appended below; an amendment leaves only as a retire listing |
| 2 | Resumption brief | where the work stands and the single next action; a stated purpose is its first line, `Purpose: <text>` |
| 3 | Remaining actions, in order | every action still to take |
| 4 | Completion criteria | observable goal-states with met/unmet marks |
| 5 | Open questions | `- [Q<n>] …`, each with its options, a recommendation and what it unblocks; copied off disk each hop; an answered one leaves only as a retire listing |
| 6 | Current rules | each goal-scoped rule's current text, verbatim, `- [R<n>] …`; copied off disk each hop, a changed one rewritten in place under its id; a retired one leaves only as a retire listing |
| 7 | Standing preferences | rules that bind beyond this chain's goal, `- [R<n>] … (pending promotion: <instruction file>)`; copied off disk each hop; a promoted one leaves only as a retire listing |
| 8 | Decisions in force | `- [D<n>] …`, the decisions the remaining actions depend on, a claim about code or state in one dated; copied off disk each hop; a settled one leaves only as a retire listing |
| 9 | Reminders | `- [M<n>] <actor> · <trigger> · <what to do> · added h<k> <date>`, every item that affects a later session ([Shape 5](reminders.md#shape-5-reminders)); copied off disk each hop; a done one leaves only as a retire listing |
| 10 | Environment to re-establish | branch, services, background tasks, the task list to recreate |
| 11 | This session | the `did: … · left: …` line and its `Re-scan: …` line |
| 12 | Review before you continue | what to read before the next action: archive sections by file and heading, the instruction file a preference points at, the command that re-reads live state; every `- Retired entries:` line the predecessor holds, carried forward verbatim, plus one per archive file and retire heading this hop used (a role chain holds them in its retired-entries index and one line naming it) |
| 13 | Direction changes | one line per change of direction, `- [h<k>] <change> (<cause>)`, a remaining action that serves no recorded goal or detour flagged `DRIFT`; copied off disk each hop with the predecessor's `- Folded:` line kept verbatim; a superseded line leaves only as a retire listing |
| 14 | Observations | session-wide observations, summarized, each claim dated |
| 15 | Suggested skills | which skills to invoke for the remaining work |
| 16 | Prior sessions | the predecessor's newest rows, then one row describing the predecessor, the table holding at most `PRIOR_ROWS_KEPT` rows (`save_point_schema.py`) |
| 17 | Resume prompt | the rails block; always last |

Without a script, the hand-writer owns the carry that `new`, `fill` and `retire` own otherwise:

- **Copy, never retype.** Every entry, `- Retired entries:` line and `- Folded:` line the
  predecessor's handoff file holds is copied with the Read and Write tools. Fold nothing by hand: a
  Direction changes line stays until a later `new` folds it.
- **Retire by moving, with a reason.** An entry that no longer binds (an answered question, a
  settled decision, a retired rule or promoted preference, a superseded amendment unit or trail
  line) leaves the handoff file only by moving into this hop's file under its retire heading: the
  entry verbatim, then a line `Retired: <reason>`. The `retire` list's `[h<k>]#<i>` ref names the
  i-th line tagged `[h<k>]`; by hand, move that line itself. An entry never leaves to meet the
  size cap.

  | Handoff-file section | Retire heading in the archive file |
  |---|---|
  | Original goal (amendment units) | `## Retired goal amendments` |
  | Direction changes | `## Retired direction changes` |
  | Open questions | `## Retired open questions` |
  | Current rules, Standing preferences | `## Retired rules` |
  | Decisions in force | `## Retired decisions` |
  | Reminders | `## Retired reminders` |

- **Point at every retirement.** For each retire heading but `## Retired rules` that this hop used,
  add `- Retired entries: <archive file> § <heading>` to Review before you continue, and keep every
  such line the predecessor holds: a dropped one leaves earlier retirements unreachable, and no
  check runs without an interpreter to catch it. On a role chain, append the new lines to
  `archive/<chain-root-stem>/retired-index.md` instead, each once, removing none, and keep its one
  `- Retired entries index:` line in Review before you continue.
- **Role chains keep their split.** Current rules, Standing preferences and Decisions in force
  stay in the standing-rules file, edited there, and the handoff file keeps their pointer lines.
- **Carry each id floor, and raise it.** Copy `next_rule_id`, `next_question_id`,
  `next_decision_id` and `next_reminder_id` from the predecessor's frontmatter, then raise each past every id this hop
  added. Never lower one, even when the highest id was retired: the next hop would offer that id
  again.

### Frontmatter shape 5

```yaml
---
type: handoff
handoff_shape: 5
checks: <CHECKS in save_point.py>         # rule-set version the file was written under
date: <ISO-8601 UTC>
topic: <kebab>
session_id: <UUID>
transcript: <absolute path>.jsonl         # or unresolved (…), as in shape 2
previous_handoff: <prior-filename>.md     # CONDITIONAL — omit at the first hop of a task
chain_root: <root-filename>.md            # replaces chain:
hop: <N>                                  # counted from the chain root, every shape included
archive: archive/<chain-root-stem>/       # relative to the handoffs directory
archive_from: <M>                         # first archive-file hop (shape 3 or later); archive files exist from M on
standing_rules: standing-rules/<chain-root-stem>.md  # CONDITIONAL — role chains only; older hops name archive/<chain-root-stem>/standing-rules.md
next_rule_id: <K>                         # first [R<n>] id this hop may assign; never lowered
next_question_id: <K>                     # first [Q<n>] id this hop may assign; never lowered
next_decision_id: <K>                     # first [D<n>] id this hop may assign; never lowered
next_reminder_id: <K>                     # first [M<n>] id this hop may assign; never lowered (shape 5)
repo: <the Handoff origin: line's first slot>
---
```

`new` writes every key; `date`, `topic`, `session_id`, `transcript` and `previous_handoff` mean
what they mean in shape 2. A fork (two successors of one predecessor) gives two handoff files with the
same `hop` and two sibling archive files, told apart by their session prefix.

### Frontmatter shape 2

```yaml
---
type: handoff
handoff_shape: 2
checks: 2                                 # rule-set version the file was written under
date: <ISO-8601 UTC, e.g. 2026-06-04T14:30:00Z>
topic: <kebab>
session_id: <UUID>                        # REQUIRED — CLAUDE_CODE_SESSION_ID at write time
transcript: <absolute path>.jsonl         # resolved + stat'ed at write, else
                                          # unresolved (session <UUID>, projects-root <dir>)
previous_handoff: <prior-filename>.md     # CONDITIONAL — omit at the first hop of a task
chain:                                    # bare filenames, root first, this file last
  - <root-filename>.md
  - <this-filename>.md
---
```

`new` writes every key. `handoff_shape: 2` is what the validator keys its checks on: a file
without the key is shape 1 (one WARN, checks skipped, exit 0); a value higher than the validator
knows is a hard failure that says "read it, do not rewrite it" (exit 3), never a partial pass.

`session_id` captures the current session for downstream chain-walkers (the sibling `retro` skill's
transcript parser, `find-handoff`'s chain validation) and is the id the below-rail
`claude --resume` line reopens. It is `CLAUDE_CODE_SESSION_ID`, resolved via Bash (skill markdown
expands only the documented string substitutions, not arbitrary env vars:
<https://code.claude.com/docs/en/skills#available-string-substitutions>). It must be a UUID with a transcript to match: `new` refuses an
unset value and a non-UUID (such as a Remote Control bridge id; `CLAUDE_CODE_BRIDGE_SESSION_ID` is
never read), and the literal `unknown` a shape-1 file may carry is refused too. Which subprocesses
carry each variable, and the form of its value, are upstream facts: read them live.

- **Pointer**: [Environment variables § Variables](https://code.claude.com/docs/en/env-vars#variables),
  the `CLAUDE_CODE_SESSION_ID` and `CLAUDE_CODE_BRIDGE_SESSION_ID` rows.

`transcript` is the session's own on-disk
record, resolved from the transcript location the docs give and `stat`ed at write; when the lookup
misses, the honest `unresolved (…)` value is stored (WARN on validate, FAIL under
`--strict-transcript`) and a later reader re-runs the same lookup.

- **Pointer**: when resolving where a session's transcript lives, fetch
  [Application data](https://code.claude.com/docs/en/claude-directory#application-data) live.

`previous_handoff` (the prior file's bare name, relative to the handoff directory, never a
`handoffs/`-prefixed path) is the backward chain pointer. The walker resolves the prior session's
id by reading that file's own `session_id`, so the pointer is stored once rather than in two fields
that can disagree. `chain:` is the whole chain root-first, the predecessor's `chain:` plus this
file; hop 1 is `[self]`, hop 2 from a shape-1 predecessor is `[predecessor, self]`. There is no
`hop` field: the hop number is `len(chain)`. The `type: handoff` frontmatter is also part of the
stable detection contract `/session-flow:find-handoff` keys off to recover a lost handoff (see
[`save-point-resume.md`](save-point-resume.md#detection-contract-consumed-by-session-flowfind-handoff) "Detection contract").

### Chain continuity, same task only

Pass `--previous <file>` only when this session actually continued that handoff's work: it resumed
from that handoff (the resume prompt loaded it), or the task/topic clearly matches. Pass
`--no-previous` otherwise; `new` requires exactly one of the two and never picks a file itself. A
shared handoff directory accumulates entries from unrelated tasks, so pointing at the newest file
regardless would splice unrelated sessions into one chain, and a later `/session-flow:retro` would
aggregate stale transcripts and decisions as if they belonged to the current work. The first
handoff of a new task is `--no-previous`, even when older, unrelated handoffs exist in the
directory. Older entries lacking `session_id` cause chain-walkers to break cleanly at the first
absent field.

**Carrying the goal forward: read it off disk, never out of memory.** With `--previous`, `new`
opens that file and reproduces its `Original goal` verbatim quote and every recorded amendment
into this handoff unchanged, with the rest of the carry ([Shape 3](#shape-3-handoff-file-and-per-hop-archive)).
Rebuilding the goal from the conversation is how the drift starts: the conversation is what
already lost it, and each rebuild is individually plausible, which is why the loss is invisible
until many hops later. The prior file is on disk and one read away. A writer that did not open it
has not carried the goal forward, whatever its text ends up saying. Same rule as the live
`TaskList` call in a session that has the task tools: the check is that the read happened, not that the result looks right. The
validator checks the copy: whatever the predecessor held must survive in the handoff file or this
hop's file (shape 3 or later), or in the successor in place or under `Superseded:` (shape 2); its FAIL
lines name what went missing.

### Legacy predecessors and unfinished skeletons

**Shape-1 predecessors are read, never rewritten.** `--previous` accepts a shape-1 file. `new`
moves the sections it has into the archive file verbatim (a `--shape 2` successor instead maps it: an
absent cumulative section becomes `None. (shape-1 predecessor had no <section>)`); the
older 7-section body (`## Task`, `## Progress`, `## Decisions made`, …) is not aliased onto the
shape-2 section names; an absent `Original goal` becomes a
`<!-- FILL: goal — RECONSTRUCTED … -->` slot that the validator refuses to pass while empty or
placeholder-shaped (settle the goal with the user, then fill it); the `Opening ask:` pointer gains
`(shape-1 root, no verbatim ask recorded)`; its `## Prior sessions` row carries the
`UNVERIFIED (shape-1 predecessor; brief: …)` cell.

**A predecessor that fails validation** (or a hand-written Python-absent file) is still
copied forward and never rewritten; `validate` says which of its checks against the predecessor
it downgrades to WARN, and why.

**Unfinished skeletons stay on disk and are never a save-point.** A `new` run that was never
filled (compaction mid-write, a fix loop that ended `UNVALIDATED`) leaves a `type: handoff` file
with `<!-- FILL` slots. `validate` fails it, `emit` refuses it (exit 1), `find-handoff` rung 1 skips
it and names it as unfinished, and `continue-in-background` cannot launch from it. `new` never
overwrites an existing target, so a re-run writes a new timestamped file beside it. Cleanup is
user-controlled, like every other handoff file.

Multiple handoffs accumulate in the directory, which is fine. ISO timestamps keep them ordered, and the
newest entry is the resume point. A continuing handoff carries the prior one's unfinished work
forward: what was still open there becomes the starting position here.
