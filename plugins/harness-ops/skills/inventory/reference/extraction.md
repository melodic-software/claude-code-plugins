# How the binary read works

Background for maintaining `scripts/inventory.py`. Read this before changing the extraction or when
a run reports a layout error. The skill body carries what a caller needs; this carries what an
editor needs.

Companion spoke: [extraction-verification.md](extraction-verification.md) covers extraction
decisions 11–12 (built-in plugins and the parser reader), known non-commands, per-lane integrity,
docs cross-check, build changes, and cost.

## Contents

- [Why the binary is read at all](#why-the-binary-is-read-at-all)
- [Shape of the artifact](#shape-of-the-artifact)
- [The extraction decisions](#the-extraction-decisions)

## Why the binary is read at all

`docs/en/commands.md` carries an "All commands" table, but it is partial: on 2.1.284 the binary
registers 39 user-facing names the table does not list, and the table marks `/ultraplan` removed
while the build still registers it. `docs/en/slash-commands` serves the skills page byte for byte. Plugin
components are on disk and need no such measure; the binary read exists only for the built-in and
bundled surfaces, which have no other complete source. Verified 2026-09-29 against Claude Code
2.1.284 by a `--binary-only --docs` run and a `cmp` of the two pages; recheck when the
`undocumented` count in `docs_crosscheck.counts` reaches zero, at which point the page could
become the source and the binary read the cross-check.

## Shape of the artifact

Through `2.1.338`, the shipped executable was a Bun standalone build: a native container with the
JavaScript bundle appended. From `2.1.339` ([changelog 2.1.339](https://code.claude.com/docs/en/changelog#2-1-339),
item `2.1.339-051`), every platform's binary is compiled ahead of time in Bun AOT format
(`BUNAOT01`) with no embedded JavaScript source bundle. Three layouts have been observed:

| Layout | Observed on | Readable source |
|---|---|---|
| Single run | 2.1.228 (PE32+, Windows) | one ~25 MB printable run under a `// @bun @bytecode @bun-cjs` header |
| Fragmented bytecode | 2.1.263 (ELF, Linux) | ~3,200 printable runs from 256 bytes to several MB, scattered through ~214 MB after the first `// @bun` marker |
| Fragmented bytecode | 2.1.284 (ELF, Linux) | ~4,200 runs joining to ~45 MB, ~243 MB file; registrar `ps` by ESM export |
| Fragmented bytecode | 2.1.318 (ELF, Linux) | ~6,000 runs joining to ~59 MB, ~338 MB file; 43 whole modules under 256 bytes, each one exported constant |
| Bun AOT (`BUNAOT01`) | 2.1.339+ (verified 2026-12-20 on 2.1.353 ELF Linux) | none: no appended JS source bundle; `binary_bundle.py` detects `BUNAOT01` and fails closed with `BROKEN: binary uses Bun AOT format (BUNAOT01) with no embedded JS source bundle` |

- **Probe**: `python3 plugins/harness-ops/skills/inventory/scripts/inventory.py --binary-only --self-check`
  on Claude Code `2.1.353` (`2026-12-20`, Linux): exited `1` with
  `BROKEN: binary uses Bun AOT format (BUNAOT01) with no embedded JS source bundle`.
  **Recheck trigger**: a release changes the binary container format or restores an extractable JS
  bundle, or `docs/en/commands.md` reaches zero undocumented built-in names so the docs lane
  replaces binary extraction.

In the fragmented layout the registrations sit in small runs (the `doctor` registration in about
1.3 KB), the hoisted name constants sit megabytes ahead of the calls that use them, and the export
map is an ESM export list rather than a CJS getter. None of the container specifics are
load-bearing in the script, and that is deliberate: parsing the PE section table would work on
Windows and then need a Mach-O load-command reader for macOS and an ELF section reader for Linux.
The script treats the file as bytes and finds the source by content.

## The extraction decisions

### 1. Region rule: every printable run above a floor, from the first marker to end of file

Taking only the single largest printable run around an anchor fails on a fragmented build: that
run holds commands and nothing else, so the bundled-skill lane returns empty while the command
lane looks healthy.

The rule, stated exactly: from the first `BUNDLE_MARKERS` occurrence to end of file, every
printable run of at least `MIN_RUN_BYTES` (256) bytes, found with one `RUN_RE` pass, joined with
newlines. `sources.binary` records `runs`, `joined_bytes`, `region_rule`, `runs_below_floor`, and
`elapsed_seconds`. `runs_below_floor` counts registration tokens (`({name:` followed directly by a
quote, backtick, or identifier) that sit in runs shorter than the floor: a registration below the
floor is counted, never silently lost. `({name: "` with a space is message prose from the bytecode
string table (2.1.284 carries two) and is not counted. The floor
is what keeps the pass cheap; measured on 2.1.263, 256 bytes recovers every named surface in about
4 seconds, while a 64 KiB floor recovers 13 of 33 names and a 1-byte floor takes a minute.

A whole module is kept below the floor: a printable run that opens with `// @bun`, not preceded by
a printable byte (`MODULE_RUN_RE`). 2.1.318 ships one-constant modules of about 220 bytes,

```js
// @bun @bytecode
// (c) Anthropic PBC. ...
// Version: 2.1.318
var Vf="WebSearch",GDi="allow_web_search";
export{Vf,GDi};
```

and the tools that import `Vf` resolved no name while the floor dropped them (8 tools, among them
`WebSearch`, `TodoWrite`, `Monitor`, `ExitPlanMode`). `sources.binary.module_runs_below_floor`
counts the modules kept this way.

A build with no marker at all falls back to the largest run around an anchor, which is what the
single-run layout needed.

### 2. Discover the registrar by three routes, never hardcode it

Minified identifiers are regenerated on every build (`xu` in 2.1.228, `eo` in 2.1.263). The
readable half of an export is what upstream maintains, so `discover_registrar_route` tries, in
order:

| Route | Shape | Recorded as |
|---|---|---|
| CJS getter | `registerBundledSkill:()=>xu` | `export-map` |
| ESM export list | `eo as registerBundledSkill` | `esm-export` |
| Canary | the callee immediately before `({name:"doctor",aliases:["checkup"]` | `canary` |

`bundled_skill_notes.registrar_route` says which one resolved. With none, the bundled lane is broken
with the existing error text.

### 3. Resolve computed names by locality, never by a single global value

Names arrive three ways. Literals (`name:"doctor"`); hoisted constants (`name:kYe` where
`kYe="simplify"` is bound elsewhere); and runtime names (a template literal such as
`` name:`artifact-${e}` ``, or a loop `for(let{kind:e,...}of ls)eo({name:e,...})`), which are one
call registering a family and are recorded as a `dynamic_roster` note, not as one unresolved
identifier.

For a hoisted constant, the locality rule is: the binding is the nearest `ident="kebab-case"`
before the registration, and a farther binding never wins over a nearer one. In 2.1.263 the same
identifier `oO` is bound to `"ehrpd"` in an unrelated module and to `"artifact-design"` closer in;
nearest-preceding picks the real one. A single-character identifier is a function-local name reused
everywhere, so it is trusted only when that nearest binding lies within
`SHORT_IDENT_LOCALITY_BYTES`; the design canvas registration (`var r="design"` a few KB ahead of
`eo({name:r,...})`) resolves, while a loop variable whose only binding is megabytes away does not.
No preceding binding is unresolved, never guessed.

The index holds only string bindings, so its nearest entry can sit behind a nearer binding it
cannot see. Every candidate, for commands, bundled skills, subagents and tools alike, must also be
the string constant the read sees under the module and scope rule that field resolution uses
(`_scoped_constant`); otherwise the name stays unresolved. In 2.1.286 the generic skill loader
builds `{type:"prompt",name:Vt,...}` with `Vt=$t?smt(e):e` in its own scope, and an unrelated
`Vt="string"` megabytes ahead would otherwise surface as a built-in command `string`.

Two further shapes, both first seen in 2.1.284:

- **Descriptor member.** `let t=c;ps({name:t.name,description:t.description,...})` with
  `c={name:o,...}` and `o="slides"` (`registerSlidesSkill`). The identifier is followed through
  `a=b` aliases to its object literal by the same nearest-preceding rule; that object's `name` and
  description stand in for the registration's member reads. When the registration sits in
  `function h(t,r){ps({name:t.name,...})}` and the module calls `h(f)`, a parameter is followed to
  its argument only when the module names `h` in nothing but that declaration and that one call,
  and the body assigns no new value to the parameter before the registration.
- **Wrapper called per skill.** The same helper called several times (`h(y);h(u);h({name:wb,...})`,
  the slides, motion and whiteboard skills), or one taking a destructured name
  (`function yr({name:e,...h},l){ps({name:e,...h,...})}` with `yr(id,e),yr(rd,e)`, ship-local and
  steward), yields one skill per call: each call's argument in the descriptor's position is an
  object literal or an identifier bound to one, and its `name` reads through up to three aliases
  and a module import (`Ln=l4`, `l4="ship-local"`). One call that cannot be read, a reference to the
  helper that is not a call (an export), or a reassigned parameter leaves the registration
  unresolved, never a partial list.
- **Factory call.** `ps(QMd(n))` with `QMd` returning `...,{name:"claude-api",...}`: the one object
  literal with a `name` field at the top level of the factory's body is the descriptor. A module
  that declares its own function of the registrar's name is not a registration.
- **Loop over a literal table.** ``for(let{kind:e,description:n}of Qi)ps({name:`artifact-${e}`,...})``
  with `Qi=[{kind:"report",...},...]`. When the table binding is an array of object literals, each
  row is expanded into its own skill and `bundled_skill_notes.rosters_resolved` records the table
  and row count. A loop over anything else stays a `dynamic_roster`.
- **Arrow over a mode table.** `description:()=>s().description(),menuDescription:()=>s().menu()`
  with `s=()=>vs[n()??"consent"]` and `vs={types:{...},hub:{...},consent:{...}}` (the `design`
  skill, 2.1.302). When the arrow returns `<local>().<member>()` (or `.<member>`), `<local>` is an
  arrow returning `<table>[<expr>??"<key>"]`, and `<table>` is an object literal of object
  literals, the field resolves with source `arrow`: `value` is the `<key>` row's member and
  `variants` lists every row's member. A row member that does not reduce to a string is left out;
  a `<key>` row that does not reduce, or no row that does, leaves the field `unresolved`.

`resolved` counts registration calls, not rows, so an expanded roster never masks an unresolved
call. A registrar call must stand alone: `productionRemoteToolsAnnounceDeps({` ends in `ps` and is
not a call to `ps`.

Built-in commands use the same constant rule for `name:EMr` (`commit-push-pr`, `limit-reset`,
`low-priority`, `claim-credit` in 2.1.284). A single-character `name:e` in a command literal is a
factory parameter and is never resolved.

Bundle markers are not module boundaries in the fragmented layout: the real bindings sit about 170
marker occurrences ahead of their registrations, so a marker-scoped rule finds nothing. Locality is
measured in bytes.

### 4. Resolve enclosing objects by brace depth, not by a text window

Minified object literals sit flush against one another:

```js
...,IWp=N7b});var $7b,DWp;var MWp=E(()=>{QH();$7b={type:"local-jsx",name:"artifacts",...
```

A fixed window around `type:"local-jsx"` spans the neighboring command and mixes its `description`
in. `build_brace_map` tokenizes the whole joined source once, tracking string, template, regex, and
comment states so a `{` inside a string is not counted, and records every matched pair. Each
command's and each registration's fields are then read from its own literal. A regex-only pass over
this bundle goes wrong in one of two ways: it misses `/artifacts` entirely, or it invents `/alias`
and `/todos` as commands.

A template substitution `${...}` is code, not text: it can hold regex literals, nested templates,
and object literals, so the main tokenizer walks it and the `}` that returns to the substitution's
depth resumes the template text. In 2.1.284 `` `prints ${to(fn.replace(/^(["'])(.*)\1$/,"$2"))}` ``
put quote characters inside a regex inside a substitution; skipping the substitution as quoted
text desynced the reader, swallowed 21 MB into one brace pair, and left 15 of 152 command literals
resolved with every canary missing.

A `/` starts a regex after a spread (`[.../^[\\/]{2}/.test(e)]`) and after the `of` of a for-of
head (`x of`, `] of`); any other `of` is a minified name, so `${of/1000}` divides.

Each module (from one `\n// @bun` header to the next) is tokenized from a clean state: no brace,
string, template or comment stays open past a module boundary. The region joins modules with
bytecode string-table text, which is not JavaScript and can open a brace or a quote that other
text closes far later. In 2.1.318 such text after the runtime header opened a brace at 5.46 MB that
closed at 58.57 MB, near the end of the 58.7 MB source. Every top-level binding inside looked
function-local, so `_redeclared_later` rejected it and the workflow, tool and plugin lanes lost
their canaries. The per-module reset confines a misread to the module it happens in.

A call to the registrar identifier whose object carries no `name:` is another module's function
sharing the minified name, not a registration; it is counted in `same_identifier_calls_skipped` and
never inflates the resolved-versus-seen gap.

### 5. Keep both registrations when two share a name

2.1.263 registers `design` twice: the canvas skill (from `registerDesignCanvasSkill`, model-invocable,
gated on the artifact capability) and the claude.ai/design hub (model-disabled). A name-keyed map
would keep whichever the bundle placed last, and a consumer deciding model invocability would read
the wrong one. Two distinct registrations sharing a name are both kept as a list under
`bundled_skills.<name>`, each carrying `collision: true`, and `bundled_skill_notes.collisions` names
them. The same registration seen twice is not a collision. Read through `registrations_of(entry)`
so neither shape is a special case.

### 6. Read the invocation-control fields

Each registration records `user_invocable`, `disable_model_invocation`, `terminal_oriented`, and
`survives_kill_switch` when the object carries them (`!0` true, `!1` false). A function-valued
field, the `verify` registration's `disableModelInvocation:()=>...`, reads as true with the key
listed under `flag_driven`, matching the binary's own serializer. On 2.1.263 `doctor` reads
model-disabled and terminal-oriented and is the one registration that survives the bundled kill
switch; `simplify` and `run` carry no invocation-control field and are model-invocable.

From those, every command, bundled-skill, and bundled-workflow record carries `user_invocable` and
`model_invocable`, each a bool or null. The rules come from the 2.1.284 bundle:

| Surface | `user_invocable` | `model_invocable` |
|---|---|---|
| Built-in command | false only with `userInvocable:!1` | the Skill tool's filter: `type:"prompt"`, no `disableModelInvocation`, and `source:"builtin"`; `local`/`local-jsx` are false; a prompt command without `source:"builtin"` is null |
| Bundled skill | the registrar's `userInvocable ?? true` | the registrar's `disableModelInvocation ?? false`, negated |
| Bundled workflow | true: the workflow becomes a `type:"prompt"` command with no `userInvocable` | the command loader calls the registration's `disableModelInvocation` function, so it is null unless the registration passes a constant |

A function-valued field is null: the registrar installs it as a getter, so its value is decided per
session. The Skill tool also drops a name that a per-machine skill override turns off; that is
settings, not bundle, and is out of scope. `integrity.undetermined` lists every null.

### 7. Resolve descriptions and argument hints statically

`description` and `argument_hint` are read by `resolve_field`, which evaluates one field of an
object literal without running anything:

| Form | Example (2.1.284) | `_source` |
|---|---|---|
| String or single-quoted literal, or a `+` concatenation of them | `keybindings-help` | `literal` |
| Template literal; each `${...}` resolves like any expression, and one that does not renders as an ellipsis | `color` argument hint | `template` |
| Identifier bound to a value, followed by the module rule below | `description:Ki` | `constant` |
| Identifier naming a `function f(...){...}`, or a call with or without arguments (a tool's `description(){...}` method is read the same way) | `description:ta` (`code-review`); `ClaudeDesign`, `Glob` tools (2.1.285) | `call` |
| `get description(){...}`, each `return` collected | `exit`, `init`, `diff`, `terminal-setup` | `getter` |
| `()=>...` | `artifact-pr-review` | `arrow` |
| A loop variable of a literal-table roster | `artifact-report` | `roster` |
| Anything else (`()=>n().description()` with `n` bound to nothing) | none | `unresolved` |

Within a returned expression, only operands in value position count: the start, after a
top-level ternary `?` or `:`, and after a `||` or `??` fallback unless the fallback is an empty
string. An operand followed by `?` is a condition, which is how
`OMt(rc()?"fullscreen":"inline")==="fullscreen"?"Toggle...":"View..."` yields the two branch
strings and not the condition's. Several values become `_variants`, and `value` is the last:
the else branch of a ternary, the final `return` of a getter, which is the default-session text in
every 2.1.284 case. An operand is a `+` concatenation whose parts may also be a parenthesized
expression (`d+(x()?m:c)+p`) or a literal array's `.join(sep)`.

A parameter of the function or method being read, a `catch` parameter, a `let`/`const` bound in a
`for (...)` head, and a declaration in an enclosing block that the reader can see are runtime
values: each is shadowed, so it never resolves to a same-named import or outer binding, and what depends on it becomes a condition, an
ellipsis, or nothing. A result whose ellipses leave no static word (`${a}\n\n${b}` with neither
resolved) is unresolved, not a value.

The 2.1.285 bytecode bundle concatenates about two thousand modules, each opening with a
`// @bun` header, and minified names repeat from module to module (`jd` is `"Workflow"` in one and
a local `"host_exit"` ternary in another). So an identifier longer than one character resolves by
module: a name its module imports resolves to the one top-level declaration in the one module that
exports it; any other name resolves inside its own module, nearest before the reader, else first
after (a function declaration always, being hoisted; a value binding only at the module's top level
and only when the read is deferred, reached through a getter, method, arrow or function-valued
field that runs after the module loads); a name neither imported nor declared there is
unresolved. A single-character identifier is function-local: a binding is trusted only within
`SHORT_VALUE_LOCALITY_BYTES` before the reader and inside its module, and a function only as the
one top-level `function X(` of its own module. A source with no module
headers keeps the plain nearest-preceding rule. A skill field that resolves to nothing falls back to
its descriptor object, then to `menuDescription`.

A description no form resolves is listed in `integrity.undetermined.description_unresolved`. That
list feeds `/harness-ops:changelog apply`'s native-drift step, which files each name the previous
run did not list, so a release that adds a shape this reader cannot follow is filed rather than
absorbed.

| Claim | Basis | As of | Recheck trigger |
|---|---|---|---|
| The bytecode bundle is about two thousand concatenated modules, each opening with a `// @bun` header, and minified names repeat between them | 2,125 `// @bun` headers counted in the bundle `read_bundle` returns for the Claude Code 2.1.285 native build (release: <https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md>, 2.1.285 entry; Bun's bytecode output: <https://bun.com/docs/bundler#bytecode>); `jd` bound to `"Workflow"` in one module and to a `"host_exit"` ternary in another | 2026-09-30, Claude Code 2.1.285 | A release drops the `// @bun` module header or the header count falls to one; `--self-check` reports it as a changed layout |

### 8. Find bundled workflows by what the registrar does

The workflow registrar has no readable export name (`function dro(o,e,r){eo().bundledWorkflows.push(
{source:"built-in",...e,script:o,disableModelInvocation:r?.disableModelInvocation})}` in 2.1.284),
so `_workflow_registrars` finds every function whose body pushes onto `bundledWorkflows` and reads
which parameter is spread (the metadata) and which carries `disableModelInvocation`: the one read
as `?.disableModelInvocation`, else the next spread parameter (2.1.333:
`push({source:"built-in",...r,script:e,...o})`). Each call's
metadata object is resolved from the call site: the first argument is the workflow script, a
template literal whose own `const e = ...` lines would otherwise win the nearest-preceding rule, so
identifier lookups anchor at the call, not at the field. `phases` resolves to the `title` of each
row of its array literal. `bundled_workflow_notes.registrar_route` is `push-site`.

A literal list of workflow names (`["autopilot","bugfix","dashboard","deep-research",...]`) also
sits in the bundle; it is a telemetry allowlist, not a registration, and is not read.

### 9. Find built-in subagents by their definition literal

A built-in subagent is an object literal with `agentType`, `source:"built-in"`, and `whenToUse`
or `getSystemPrompt`; the last requirement drops runtime context objects that copy `agentType`
and `source` from a definition. How the definition is registered (the roster function, a chunk
export, a feature's own spawn) does not matter for finding it. `agentType` is a literal or a
constant resolved by the nearest-preceding rule against PascalCase or kebab-case bindings
(`bF="fork"`, `WSr="claude-code-guide"` in 2.1.285).

`roster` comes from the function whose array initializer holds a known agent and whose pushes add
more, in 2.1.285:

```js
let n=[D5];if(!br())n.push(Cvt);if(!zit()){let{CLAUDE_AGENT:s}=import.meta.require(...);n.push(s)}
if(FL())n.push(uw,u8);if(ire())n.push(tot);if(...)n.push(Rvt);return n
```

An agent in the initializer is `default`, one pushed is `conditional`, one never named is
`absent`. An agent defined in another chunk is reached by its export name: every
`export{X as NAME}` for a three-character-or-longer binding is read, since the chunk's own closing
export can name it plainly (`export{qHe}`) while a later statement renames it. `tools` and
`disallowedTools` resolve element by element (literals, tool-name constants, one level of
`...spread`); `get tools(){...}` is `getter` and `tools:uw.tools` is `reference`, each null. A
spread reads the binding its own module and scope see, not the nearest same-name binding in the
bundle. When that binding is not an array literal, is itself a bare or conditional assignment
rather than a declaration, or any other code assigns it (a conditional write in the same block such
as `if(c)pY=["B"]`, a nested block, a function such as `function init(){pY=["B"]}`, or an
expression-bodied arrow such as `()=>pY=["B"]`), the list is `partial`. Under the parser reader,
code that may change the array without assigning it (`pY.push("B")`, an alias, an export) makes
it `partial` too, unless section 12's following ([extraction-verification.md](extraction-verification.md#12-resolve-bindings-with-a-parser-when-selected)) shows nothing changes it.

### 10. Find built-in tools by shape, not by builder

The tool builder is a single-character minified name reused by unrelated modules, and some tools
(`Monitor`, `Artifact`) are plain objects never passed to it. The shape is what holds: an object
literal with top-level `name` and `maxResultSizeChars` (a value or a getter), or with top-level
`name` and a string `registryToolId`, for tools built by a builder that adds the result cap itself
(`SearchPlugins`, `ListSkills`). `isMcp:!0` marks the MCP tool template and is skipped. A tool
name is PascalCase, snake_case, or an MCP-style `<verb>__mcp__<server>` name.

Tool-name constants sit megabytes ahead of use, and unrelated modules rebind the same identifiers
in between (`no="SendMessage"`, then `no="column"`; `yh="SendUserFile"`, then
`yh="system_assigned_managed_identity"`). The index holds only tool-shaped values, PascalCase or
snake_case, and `resolve_tool_ident` takes the nearest PascalCase binding, falling back to
snake_case only when none precedes. A name read from a parameter (`name:e.name`, or a lone `e`
with nothing bound in reach) is a factory: `factory_definitions` counts it and nothing is guessed.

Per tool: `description` through `resolve_field` with methods read as getters (`async
description(){return X}`), which often yields the per-call permission text or nothing, so
`search_hint` is kept beside it; `deferred` from `shouldDefer`, `always_load` from `alwaysLoad`
(absent is false, `!0`/`!1` as written, anything else null and listed in `flag_driven`); `gated`
when the literal carries `isEnabled`; `aliases`, with `aliases_source` always written: `literal`
when every element resolved, `absent` when the tool declares none, `partial` when an element of
the array (a `...spread` included) did not resolve, so the list is a floor, and `unresolved` when
the field is not an array literal; `user_facing_name` when it differs.
