# How the binary read works

Background for maintaining `scripts/inventory.py`. Read this before changing the extraction or when
a run reports a layout error. The skill body carries what a caller needs; this carries what an
editor needs.

Contents: [Why the binary is read at all](#why-the-binary-is-read-at-all) ·
[Shape of the artifact](#shape-of-the-artifact) ·
[The extraction decisions](#the-extraction-decisions) ·
[Known non-commands](#known-non-commands) · [Integrity, per lane](#integrity-per-lane) ·
[Docs cross-check](#docs-cross-check) · [When a build changes](#when-a-build-changes) ·
[Cost](#cost)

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
it `partial` too, unless section 12's following shows nothing changes it.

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

### 11. Find built-in plugins by the registry the binary keeps

Built-in plugins (`cc-plugin-*@builtin`) are function-hooks plugins compiled into the binary. Three
pieces, each found by a property name or string literal the minifier keeps:

| Piece | Found by | Read |
|---|---|---|
| Registrar | a function whose body is `x().builtinPlugins.set(e.name,e)` | its name, and every name its module exports for it |
| Loader | the function that sets `builtinPluginsInitialized=!0` | each `L("cc-plugin-x",()=>import.meta.require("/$bunfs/root/chunk-….js"))` call and the conditions it runs under |
| Plugin | each call of the registrar (or an import of it) with an object literal | the plugin's fields, with `...spread` descriptors merged in source order |

The loader in 2.1.287:

```js
if(e.builtinPluginsInitialized)return;if(e.builtinPluginsInitialized=!0,L("cc-plugin-sec-default",…),
L("cc-plugin-agents-md",…),L("cc-plugin-telemetry",…),a.CLAUDE_CODE_ENTRYPOINT!=="local-agent"){
if(L("cc-plugin-plugin-authoring",…),L("cc-plugin-mods-guide",…),!c7r())L("cc-plugin-tips",…),…}
let i=a.CLAUDE_CODE_ENTRYPOINT!=="local-agent"&&!c7r();if(i)L("cc-plugin-diff",…);…
```

`load_guards` lists the raw condition text each call runs under, outermost first; `[]` is
`unconditional`. Every operand of an `if(...)` but the last runs before the test, a `let i=...`
alias is expanded where `if(i)` reads it, and an `if(x)` whose body always exits (a lone
`return`, `return v` or `throw`, or a block whose last statement is one and which holds no other
exit or loader call) adds `!(x)` to what follows, unless `x` is exactly the loader's own latch. Any
other exit, a latch test inside a compound condition, a call in any other position, or an `else`
anywhere in the body leaves `load` null from there on. A plugin required at several call sites is
`unconditional` when any site is; otherwise it keeps the guards only when every site was placed
under the same ones, and `load` is null when they differ (`load_guards` is one conjunction and holds
no either-or). The guard text is minified code, kept verbatim: `c7r()` is a runtime check
this reader does not evaluate. `in_loader` is false for a registration the loader never requires
(listed in `registered_not_loaded`; not proven live, so overlap detection skips it), and null when
no loader was found.

Per plugin, from the merged fields:

| Field | Rule |
|---|---|
| `name`, `description`, `version` | `resolve_field`, then a bare identifier as a module constant under the name rule's wider locality (a plugin module's `var K="cc-plugin-agents-md"` sits kilobytes ahead of the call), then `obj.key` as a string field of the module object literal `obj` |
| `id` | `name@<marketplace>`, the marketplace read from the one `` `${t}@${_i}` `` template inside a function of the registrar's module that walks `.builtinPlugins`, with `_i="builtin"` |
| `aliases` | the short names of the `["diff","cc-plugin-diff"]` pairs the bundle maps |
| `default_enabled` | `defaultEnabled` as written; absent is true only when the consumer's `defaultEnabled??!0` is the one default rule in the registrar module's functions that walk `.builtinPlugins`, or in a function of that module they call (`absent-default`); missing or ambiguous there, absent is unknown and partial |
| `enabled_from_policy_only`, `enabled_from_trusted_settings_only` | as written; absent is false |
| `gated`, `gate_flags` | `isAvailable` present; each `f(FLAG,DEFAULT)` call in it whose first argument reads a `tengu_` string, through one identifier, a `()=>"tengu_x"` arrow or a `function f(){return"tengu_x"}`. An identifier gate is its binding or the body of the `function` it names. Other terms of the gate are runtime state and are not listed |
| `skills` | the `skills` array: an object, an identifier bound to one (through `Object.freeze`), or a module function `f("run",{...})` returning an object literal whose `name:w[e]` reads a literal table and whose `...r` spreads the argument. In that literal a `...COND&&{...}` spread shadows only its own keys, which read as unresolved |
| `agents`, `commands` | the function-hooks manifest's embedded files (`files:{"agents/author.md":`---…`}`), frontmatter `name` and `description`; plus commands passed to `.command.register(obj)` or `.registerCommand(obj)` in the module when the manifest declares `command.register`. An argument that is the enclosing arrow's own parameter, or an object literal that opens by spreading it (`(c)=>i.command.register({...c,name:"diff"})`), is a pass-through and is skipped |
| `hook_events` | the manifest's `scan.hooks` (or `shipped.hooks`); `[]` without a hooks module |
| `mcp_servers` | the field's form (`getter`, `value`) or null; the server list is decided per session |

Absent by proof stays absent; absent or unknown because a read failed is named in the record's
`partial`, and any non-empty `partial` degrades the lane. Behind an unresolved spread an absent
key is unknown, not absent. A quoted, computed or shorthand key counts as an unresolved spread in
the plugin object and the manifest alike, and a key written before an unresolved spread is dropped as unknown,
since the spread may override it (a `name` dropped this way leaves the registration in
`unresolved_names`). Per field:

| Field | Reported as `partial` when |
|---|---|
| `id` | the marketplace id did not resolve to one value from the registry walk's template |
| `description`, `version` | the field is present but unresolved, or absent behind an unresolved spread |
| `load` | the loader requires the plugin but the walk could not place the call (`load_guards` null), including any call after an unrecognized exit or a compound latch test, or its call sites are guarded differently and none is unguarded |
| `default_enabled`, `enabled_from_policy_only`, `enabled_from_trusted_settings_only` | not a `!0`/`!1` literal, or absent behind an unresolved spread (`default_enabled` also when the consumer's `??!0` rule is not found) |
| `gated` | `isAvailable` absent behind an unresolved spread |
| `gate_flags` | the gate expression did not read (getter, method, unbound identifier, unsplittable call, a `function` body showing no flag call), or a flag's default did not resolve. A list that did read is still a floor: `builtin_plugin_notes.floors` |
| `skills` | the field is not an array, an element did not resolve, or a skill's name, description or `user_invocable` did not resolve; also any embedded `skills/*/SKILL.md` problem below |
| `agents`, `commands`, `skills` (embedded files) | the manifest's `files` value or a path in it is not a literal, a file's text is not a literal or holds a `${...}` substitution, or its frontmatter has no `name` or a `description` `_frontmatter` does not parse (plain scalars, folded across indented lines, and `\|`/`>` block scalars parse) |
| `commands` (registered) | the manifest's `calls` is not a literal array, it declares `command.register` and no command resolved, a registered object or its name or description did not resolve, or one name is registered with two different records (both are kept) |
| `agents`, `commands`, `skills`, `hook_events` | a hooks module (or an unresolved spread) with no single readable manifest in the module |
| `hook_events`, `commands` | the manifest's `hooks` or `calls` is not a literal array, or the manifest or its `scan`/`shipped` object holds a spread |
| `hooks_module`, `user_config`, `classic_hooks`, `mcp_servers` | absent behind an unresolved spread; `classic_hooks` also when present and not an object literal, or when the object holds a spread or a quoted, computed or shorthand key (the keys it lists are then a floor) |
| `registration` | the name is registered more than once: the registrar is a `Map.set`, run order is not read, so the kept (first) record may not be the live one |

`builtin_plugin_notes.mods_flag_in_bundle` is whether the bundle still spells
`tengu_plugin_hooks_modules`. The per-account values beside these fields (`builtin_plugin_state`)
are a disk read, not an extraction: the global config's `cachedGrowthBookFeatures` and the
`enabledPlugins` maps, joined to the lane by plugin `id` and `gate_flags[].flag`.

`aliases` and `gate_flags` are floors by construction and are listed in
`builtin_plugin_notes.floors`. Lane-level gaps are advisories, not record fields: unresolved
registration names, a loaded plugin with no registration, a registration the loader never
requires, a name registered twice, and no loader found. A registration whose name is a one-letter parameter (a test seating any plugin) is
`factory_registrations`, never guessed. A call of another module's same-named function is not a
registration: the callee must be the registrar's own name in its module, or a name imported from
an export of it.

| Claim | Basis | As of | Recheck trigger |
|---|---|---|---|
| The loader requires 20 built-in plugins on 2.1.333, each with one registration, and only `cc-plugin-plugin-authoring` and `claude-platform` declare skills; diff's `/diff` command comes from the hooks API | `inventory.py --binary-only` on the 2.1.333 native build: `builtin_plugin_notes.loaded_not_registered` empty, every plugin's `partial` empty but the accepted floors below. Derived per run, so no document restates the roster | 2026-12-01, Claude Code 2.1.333 | `--self-check` reports the `builtin_plugins` lane degraded or broken, or a run's plugin names change |
| Accepted floor: `cc-plugin-hipaa-default`'s `gate_flags` stays partial, so the lane's partial-plugin advisory names it. Its `isAvailable:yat` is a function declaration that reads a per-host stamp store and `Uo("hipaa")`, with no `tengu_` flag call: the gate is runtime state, not a flag | `inventory.py --binary-only` on the 2.1.333 linux-x64 native build: `partial: ["gate_flags"]`, `gate_flags: null` | 2026-12-01, Claude Code 2.1.333 | the gate reads a flag through a direct `f(FLAG,DEFAULT)` call, or the advisory names another field of it |
| Accepted floor: `claude-platform`'s `skills` and `gate_flags` stay partial, so the advisory names it. The field is `get skills(){return Kte(l)&&!Cke("claude-api")?o??=P():void 0}`, a per-session getter over a skill object built at run time. Its gate `isAvailable:m` reads `tengu_peppy_crescent` through a per-login answer cached on session state, several hops past the one identifier the gate rule follows | `inventory.py --binary-only` on the 2.1.333 linux-x64 native build: `partial: ["gate_flags", "skills"]`, `skills: []` | 2026-12-01, Claude Code 2.1.333 | the field becomes an array of object literals, the gate reads the flag through a direct `f(FLAG,DEFAULT)` call, or the advisory names another field of it |

### 12. Resolve bindings with a parser, when selected

`--reader` picks who answers the binding questions the sections above ask (which declaration a
name reads, whether anything writes or changes it). `regex`, the default, is the text reader the
sections above describe. `parser` parses each module with acorn and resolves names with
eslint-scope, installed on first use from the committed lockfile (`scripts/js/`, under
[on-demand dependencies](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/on-demand-dependencies/README.md)); it
needs node and npm, and without them the binary source is broken with the repair command, never a
regex answer. `compare` runs both and breaks the report on any value that differs between them;
the changelog skill's native-drift pass reads each new build that way.

A module is a printable run that opens with `// @bun`. When Bun's module table decodes, a run
outside the module graph's bytes (module sources and table) is not a module, and is never parsed.
`marker_runs_outside_graph` in the binary source counts the runs left out.

| Claim | Basis | As of | Recheck trigger |
|---|---|---|---|
| One marker run sits outside the module graph, and parsing it fails | [#12278](https://github.com/melodic-software/claude-code-plugins/issues/12278); `TestBootstrapStub` in `scripts/test_parser_reader.py` holds the shape | 2026-11, Claude Code 2.1.316 | `marker_runs_outside_graph` reads 0 or more than 1, or a run inside the graph reports `Unexpected token` again |

The parser stays opt-in because it reads the Explore and Plan `disallowed_tools` partial on
2.1.284 to 2.1.288 (the claim below), where the regex reader reads a literal it cannot back:
nothing the text reader sees rules out the sinks below. Making the parser the default is tracked
in [#5901](https://github.com/melodic-software/claude-code-plugins/issues/5901).

A spread (section 9) keeps its literal under the parser only when no code can change the array.
A reference other than a spread into an array or call and a member read used as a value is
followed, inside a module by the helper's `flow` op and across modules by `_flow_holds`:

- an alias (`var Gr=pY`, `q=pY`), whose own reads are followed;
- a `return`, followed to every call of a function bound to one plain name;
- an argument, followed into the callee's parameter, the callee being every function the name can
  hold, resolved back through parameters and object-literal arguments (`gn(e,{hook:n})` called as
  `gn(x,{hook:!1})` holds no function); a destructured key's default (`{hook:n=d}`) counts whenever
  the argument's value may be undefined (`undefined`, `void 0`, a missing argument, a variable with
  no initializer, a `var` read before its initializer runs, an imported binding), a key the literal
  lacks is read from `Object.prototype`, which the walk then trusts not to hold it, and a literal
  setting its prototype (`__proto__:`) stays partial;
- a method of the array: one that never changes it, with its callback's array parameter followed
  (`some`, `every`, `forEach`, `map`, `filter`, `find*`, `flatMap`, `reduce*`), or a name neither
  `Array.prototype` nor `Object.prototype` holds, whose call throws before anything runs;
- an export, followed into every module whose import or re-export declaration takes that name, read
  from the AST, and again through a re-export;
- an argument to an imported function, followed into that function's parameter in the module the
  import's `from` path names in Bun's module table (an external, unknown or unexported source
  stays partial).

Anything else stays partial: a hop the walk cannot resolve (a callback that is a parameter of an
exported function, an object property, `await`, `arguments`), a module with a direct `eval`, an
exported name any module reads by name as a property (`ns.pY`, `{pY}=ns`), since a module
namespace reaches the export that way, and a bundle with a sink for a name the walk trusted.

The walk trusts names as built in: each method it calls on the array (`some`, `includes`), each
name it relies on the prototypes not holding (`has`), and the lookups of a coercion
(`Symbol.toPrimitive`, `toString`, `valueOf`, `join`) when the array is an operand of `+`, `==`
or a template. Which object a prototype is reached through is not followed, since there is no end
of ways (`var A=Array`, `globalThis.Array`, `Array["proto"+"type"]`, `Reflect.get`,
`[].__proto__`, a parameter). The rule watches the writes instead (the helper's `sinks` op): a
member write of a trusted name, a write whose computed key may be one, a trusted name passed as a
string or `Symbol.x` argument to any call, an object literal holding one given to
`Object.assign`, `defineProperties` or `setPrototypeOf`, a definer (`Object.defineProperty`,
`Reflect.set`, `__defineGetter__`) given a key that may be one or read other than as a direct
callee, an alias of `Object` or `Reflect` (a destructuring declarator is none when each definer it
takes, as in `var{defineProperty:f}=Object`, is never written again and only called, each call
then checked as that definer's, and every other key it takes is a static that defines nothing
and hands out no code, such as `getPrototypeOf` or `keys`), a prototype swap (`__proto__=`,
`setPrototypeOf`, and a `__proto__` set through `Reflect.set(o,"__proto__",p)` or an own
`__proto__` property given to `Object.assign`, as in `{["__proto__"]:p}`), and a write to
an undeclared name that is a trusted one (`Promise=f`). A key is a name when it is a string, a
template without substitutions, or `Symbol.x`. A computed key is known when every value it can
take is: a literal, a number (arithmetic, `++`, unary minus), a boolean or `typeof` result, or a
variable each write of which is one of those, so a loop counter (`o[i]=`) or a TypeScript enum
(`e[e.X=1]=`) writes no trusted name. In code that runs strict (a module with an import or
export, or a program whose first statement is `"use strict"`), a key that is not known is still
bounded when it is a `+`, which makes a number or a string starting with its left side's value
and ending with its right side's (`o[n+1]=` ends in a digit), or a `+=`, by its right side the
same way; a template, which starts and ends with its own text; a `?:` or logical branch, a
sequence's last expression or an `=` assignment's value that is bounded; a variable each write
of which is bounded; or a parameter with no default, pattern or rest, never written, of a
function bound to one name, never exported, only ever called directly with no spread up to it,
not reading `arguments` and not declared in a block, which holds what each call passes. Sloppy
code, the code a `Function` call folds to included, can call a function through `f.caller` and
binds a block function's name outside its block, so there only a known key is bounded. A bounded
key that cannot spell `__proto__` writes only the trusted names it may spell; any other key may
write every one. A target is cleared only
when it is provably fresh: a literal, a function, or `new` of a class declared in the module with
no superclass and no constructor returning a value; `new` of a built-in constructor named by its
unshadowed global name (`Error` and the other native errors, `Map`, `Set`, `WeakMap`, `WeakSet`),
which trusts that name; a call of the global `Object.create`, or the object an `Object` definer
returns, which trusts `Object` and `create` or the definer's name, since any of them can be
replaced first; `this` in the constructor of a class with no superclass, or in a function every
reference to which binds it to a fresh object (`r.bind(b,c)`, trusting `bind`). A derived class's
`this` is whatever `super()` returns, so it is fresh only in a class extending one of those
built-ins, trusting that name; `new` of such a class is fresh the same way. `super()` calls the
class's own prototype, so the class counts only while every reference to it is a `new`, a named
member read that writes nothing, the right of `instanceof`, a superclass or an `export{...}`.
These hand the class on only as `new.target`, an instance's `constructor`, `this` in a getter or
method, or an importer's binding, none of which is a fresh target, so a prototype swap through
one is a sink. Also fresh: a `?:` whose branches both are; a variable
that only ever holds one of those, or is assigned one before any read in its own function; the
`prototype` of a function or class declared in the module whose every reference is `F.prototype.k`
with a named key other than `constructor` (a call, `new`, or
`F.prototype.constructor` leads back to F, which could replace it); and a parameter never written,
when every call of its function passes one (not followed for a function that reads `arguments` or
is declared in a block, which sloppy code can change or call unseen). For an exported function
those calls include every importer's: `sinks` holds the hit as pending, and it clears only when
each module importing the export calls it directly with a fresh argument (the helper's
`fresh_args` op), none re-exports it, and no module loads its file whole or loads a file the
parser cannot name. Every module is then checked for the names the cleared targets trusted as
well. `Reflect.set`'s receiver, when given, must be fresh too. A module that does not parse or
calls `eval` is a sink, and so is code built from a string: global `eval` other than a direct
call, the global `Function` used other
than for `typeof`, `instanceof`, a `.prototype` read that cannot reach `constructor` (every
further member, past any call on the way, names another key, a computed one known not to spell
it, and the chain ends discarded, tested, compared or written, never held, passed on or the left
of `instanceof`) or a build cleared below, any member read or destructured whose key is or may
spell `eval` or `Function` (`globalThis[k]` or `const{[k]:f}=o` with `k` only ever `"eval"`), a
read of `constructor` (by name, by a computed key that may spell it, as an unknown key does while
a loop counter or `n+1` does not, or as a destructured key; every
function's `constructor` is `Function`, as in `(()=>0).constructor("...")()`) other than one that
is discarded, tested, compared with `===` or `!==`, the right of `instanceof`, or followed by a
`.name` read or a plain `.prototype` write, since coercing it or writing a key it lacks runs a
method with it as `this`. That exemption covers only a key that cannot also spell `eval`,
`Function`, a vm runner, `__defineGetter__` or `__defineSetter__`: a computed read whose key may
spell one of those counts wherever it stands, inert or not. An unknown key (a `for in` key, or any
key in code that may run sloppy) may spell all of them, so a discarded or tested `o[k]` such as
`for(k in o)if(o[k])` is a `function-constructor` hit; and node:vm,
since code in a new context still reaches this realm (`this.constructor.constructor("...")()`
inside `runInNewContext`): any load of `vm` or `node:vm` except an import naming only
`isContext`, and a runner's name
(`runInThisContext`, `runInNewContext`, `runInContext`, `compileFunction`, `SourceTextModule`,
`SyntheticModule`) read or destructured from any object. On each of 2.1.284 to 2.1.288 that
includes 4 modules calling `Function` (lodash's `Function("return this")()`, a
`new Function("")` probe, an unused syntax check, and ajv running the validator code it
generates), 3 with a member `.eval(...)` (a CEL evaluator, the workflow runtime, a CLI command
definition), and 1 with a direct `eval` (protobufjs's `inquire`); on 2.1.288, 5 more use `vm` (the
workflow runtime, the plugin loader, a test kit). A load the scan cannot name (below) may load
`node:vm`, so it is a sink too.

`Function(...)` and `new Function(...)` build a function from strings and run none of its body;
only a call runs it. So a use of the global `Function` is no sink when the function it builds is
discarded (an expression statement, a sequence operand other than the last, as in
`try{return new Function(""),!0}catch(e){return!1}`, or a conditional branch or the right
operand of a logical expression whose own value is discarded), nor when it is called directly
(`Function("return this")()`) with every argument a string literal or a template without
substitutions and the code those spell, parsed with acorn as an unnamed function expression in a
module, holds no sink by this same rule (followed up to 4 folds deep). The module goal rejects
what only sloppy code allows (`with`) and parses the rest the same, except an HTML-like comment,
so text holding `<!--` or `-->` is not folded. `test_reader_findings` pins the three shapes #9983 reports
on 2.1.310 (lodash's probe, the `new Function("")` probe, an unused syntax check) as clearing;
ajv's generated code is no constant and stays a sink. Folded code that loads a file
(`import("...")`, `require("...")`) is a sink too, since the bundle's load scan never reads it.
Any other use stays a sink: a stored function
(`var F=Function("...");F()`), a body that is no constant (`Function(s)()`), `.call` or `.apply`
on the result. The folded calls trust the global `Function` itself, so the rule counts `Function`
among the trusted names: a write of it (`Function=g`, `globalThis.Function=g`), a definer given
the key `"Function"`, or a computed key that may spell it, in any module, is a sink. Another call
given the string (`tagTester("Function")`) is not: a callee that could write it by its parameter
holds a computed write of its own. `Object` and the built-in constructors above count the same
way.

The bundle is not a closed world: a module can be loaded whole as a namespace, where a computed
read (`N[k]`) or an enumeration (`Object.values(N)`, `{...N}`, `for in`) reaches an export
without naming it. `read_bundle` names each module's own file from Bun's standalone module table
(after the `---- Bun! ----` trailer, the offsets block points at 52-byte records whose first two
(offset, length) pairs are the module's path and source). An export hop's files are that path and
every file its importers name in `from"..."`; with neither, the file is unknown and the hop stays
partial. Every whole load of one of those files (`import*as N from`, `export*from`, `import(...)`,
`require(...)` or `import.meta.require(...)` with a literal path, found in the AST by the helper's
`loads` op) is followed by the `namespace` op, and the hop stays partial unless each one only reads
other exports by name: a member read that is not a call (`ns.f()` hands `ns` to `f` as `this`), an
object pattern with no rest element, a record property (`e={names:ns}`) whose variable is never
written again and is only read by name or tested (`e?...`, `e&&...`), and an `import()` that is a
statement, awaited, or an element of `await Promise.all([...])` destructured by an array pattern.
`export*` stays partial. `import.meta.require` counts only when the module reads `import.meta` by
name alone. Those shapes trust built-ins the sink rule then watches: `require`; `constructor` for
`await`; `Promise`, `all`, `resolve`, `then`, `constructor`, `Symbol.species`, `Symbol.iterator`,
`next` and `return` for `Promise.all` and the array pattern; and on a record, any name read that
the literal does not hold. A promise settled with the namespace reads its `then` export, so the
file's module must be known and export no `then`. A load the scan cannot name (`import(x)` with a
specifier that is no literal; `require`, `import.meta.require` or `x.require` aliased, `.call`ed,
behind a comma, or called with no literal; a computed member or destructured key whose value, read
or bounded as the sink rule reads a computed key, may be `require`, as in `module[k]`,
`x["req"+"uire"]` and `{[k]:r}=globalThis`, other than the target of a plain `o[k]=v`) could
load any file whole, so any such module fails every export hop; `typeof require`,
`require.resolve`, a binding named `require`, and a `.require` member read that is only tested
(a `&&` operand other than the last, an `if`, loop or `?:` test, a `!` operand, as in lodash's
`w&&w.require&&w.require("util")`) do not count. A computed read whose key is a `for in` key, a
parameter the rule cannot bound, or a `+` whose sides may start and end `require` (`k+s` with
`k="re"`) counts; in strict code `e[n+1]` and `` e[`on${n}`] `` do not.
A template `import()` whose specifier starts with a bare package name
(`` import(`@withfig/autocomplete/build/${e}.js`) ``) counts too: no source read shows that a bare
specifier cannot reach a file embedded in the executable (pointer: Bun's
[standalone executables](https://bun.com/docs/compiler/executables#embed-directories) page).

A named loader is followed instead: an alias of `import.meta.require` or `require` that a
module-scope declarator initializes, never written again and exported by name other than
`default` (Bun's runtime chunk: `var Fe=import.meta.require;export{...,Fe}`, the helper's
`aliases`). Every import of an exported alias name, in any module, holds the loader. A call of it
with a literal specifier loads that file whole, followed by the `namespace` op like
`require(...)`, and a literal `vm` or `node:vm` is a sink. Any other use (a call with no literal,
an alias, an escape, a re-export, in an importer or the runtime chunk) counts as a load the scan
cannot name, in the sink rule too. The alias stays such a load when Bun's module table names no
file for its module or any module loads that file whole, since `R.Fe(s)` on a namespace of it
reaches the alias unseen.

On 2.1.284 to 2.1.288 the chunk
re-exporting the Explore and Plan array as `ARTIFACT_FAMILY_TOOL_NAMES` is loaded whole 13 to 14
times, each read by name, but on 2.1.288 3 modules hold a load the scan cannot name without a
computed key.

Stated assumptions, not checked:

- Code built from strings is not analyzed, only counted as a sink (above), except a direct call
  of `Function` on constant strings, whose code is scanned as written.
- An accessor or definer read off a prototype as a value is not followed:
  `Object.getOwnPropertyDescriptor(Object.prototype,"__pro"+"to__").set` hands out the
  `__proto__` setter, which swaps any object's prototype when called, and the same read of
  `__defineGetter__` hands out a definer that takes any key. Neither read is counted.
- `Function` and its `constructor` reached only reflectively are not counted: a key handed to a
  call (`Reflect.get(f,"constructor")`), a property descriptor, or an enumeration of a
  prototype's keys.
- An array method a JavaScriptCore build adds that V8's `Array.prototype` lacks is read as
  throwing by the method rule.
- A spread is a copy of the elements, the reading both readers rest on: the sink rule does not
  watch `Symbol.iterator` or the array iterator's `next` for a spread.

| Claim | Basis | As of | Recheck trigger |
|---|---|---|---|
| On 2.1.284 to 2.1.288 the Explore and Plan `disallowed_tools` spread an exported array whose importers spread it, call `includes`, alias it and return it to a `.some(t)` caller whose `t` holds `!1`, re-export it, and pass it to an imported function that only calls `has`/`includes` on it. The walk follows each hop, including every whole load of the re-exporting chunk, and trusts `some`, `includes` and `has` plus the built-ins those loads rely on; on 2.1.288 3 modules hold a load the parser cannot name without a computed key, and every build has sinks for them (on 2.1.288, with only `some`, `includes` and `has`: at least 178 modules with a write whose key may be any name on a target not shown fresh, 92 with a definer given such a key, 22 with a prototype swap, 11 with a definer read other than as a callee, and at least the 8 running code built from a string listed above), so both lists read partial under the parser | `inventory.py --binary-only --reader=compare` on each native build: no value->value change, the four Explore/Plan values wrong->unresolved; the helper's `sinks` op over every module of 2.1.288; `test_reader_findings.TestInstalledBuilds` pins it where the builds are installed | 2026-10-02, Claude Code 2.1.284 to 2.1.288 | A run under the parser reads either list literal, or `compare` reports a value change |

## Known non-commands

Strings that match a naive `name:"…"` search but are not slash commands. Each was verified by
reading its surrounding code:

| String | What it actually is |
|---|---|
| `alias` | A sandboxed-shell builtin, beside `nohup`, `srun`, `timeout`, `sleep` |
| `todos` | A session-cleanup hook name |
| `mcp__` | An MCP tool-name prefix |
| `stub` | A disabled placeholder (`isEnabled:()=>!1`) |
| `workflow-launch-exec` | Internal handoff for server-launched workflows |

The `type:` requirement plus brace-depth resolution excludes all of these. `INTERNAL_NAMES` marks
the remainder that are real registrations but never user-typed.

## Integrity, per lane

`check_integrity` returns `lanes` (`builtin_commands`, `bundled_skills`, `plugin_backed`, and
`bundled_workflows`, `builtin_agents`, `builtin_tools`, `builtin_plugins` whenever those were extracted), each with its own `status`, `problems`, and
`advisories`. One rule for one state: the top-level `status` is
the worst lane. `broken` at the top level means every lane is broken or the binary is unreadable; a
run with at least one healthy lane is at most `degraded`, with each broken lane's problems restated
as top-level advisories prefixed by the lane name. The exit mapping is `ok` 0, `broken` 1,
`degraded` 3, and a single broken lane never voids the healthy lanes' counts.

| Lane | Breaks on | Degrades on |
|---|---|---|
| `builtin_commands` | a canary command absent; command yield under `MIN_COMMAND_YIELD` | nothing lane-specific |
| `bundled_skills` | no bundled skill resolved | an unknown registrar-shaped export (either export shape); computed names unresolved; a dynamic roster; registration literals in runs below the floor |
| `plugin_backed` | a `PLUGIN_BACKED_CANARY` name absent | nothing lane-specific |
| `bundled_workflows` | no `bundledWorkflows.push` registrar; a `WORKFLOW_CANARY` name absent | a registration whose name did not resolve |
| `builtin_agents` | no definition resolved; an `AGENT_CANARY` name absent | a definition whose `agentType` did not resolve; the roster function not found |
| `builtin_tools` | no definition resolved; a `TOOL_CANARY` name absent | a definition whose name constant did not resolve (a factory does not degrade: it is counted) |
| `builtin_plugins` | no `builtinPlugins.set` registrar; no registration resolved; a `PLUGIN_CANARY` name absent | the loader not found; a registration name unresolved; a plugin the loader requires with no registration; a registration the loader never requires; a plugin with a non-empty `partial` |

The CLI-version advisory is top-level, not a lane's. `integrity.undetermined` is informational: a
runtime-decided field is a property of the build, not an extraction failure, so it never degrades
a lane.

## Docs cross-check

`scripts/docs_crosscheck.py` runs only with `--docs` and writes `docs_crosscheck`. It reads the
binary lanes and never changes them.

`parse_commands_table` reads rows of the form ``| `/name <args>` | text |`` under
`## All commands`, stopping at the next `##`. From each row: the synopsis after the name, a
leading **Skill** or **Workflow** marker, `Alias for`/`Alias of` `/x` at the start (the row is an
alias), `Alias:`/`Aliases:` lists and "`/x` and `/y` are aliases" (the row declares aliases),
"`/x` is an alias" naming the row itself (an alias whose target the row does not state), and
`Removed` or `Removed in vX.Y.Z` at the start. Anchoring on the start is what keeps `/reload-skills`
("how many were added or removed") from reading as removed, and present tense is what keeps
"Before v2.1.212, `/bug` and `/share` were aliases of `/feedback`" from declaring anything.

| Status | Docs | Binary |
|---|---|---|
| `documented` | a row, not an alias, not removed | registers the name or has it as an alias |
| `undocumented` | absent | registers it (internal names are left out) |
| `alias` | an alias row, or an alias another row declares | has it as an alias |
| `docs_alias_but_registered` | an alias | registers it as its own name |
| `removed_in_docs` | a removed row | absent |
| `removed_in_docs_but_registered` | a removed row | still registers it |
| `docs_only` | a row or a declared alias | absent |

Each entry also carries `binary_kind`, `docs_kind`, `kind_mismatch`, `docs_args`, `docs_summary`,
`docs_alias_of`, `binary_alias_of`, `alias_disagreement` (aliases only one side lists), and
`changelog`. `parse_changelog` walks `## X.Y.Z` headings and, for each name, records the earliest
version whose lines mention `/name` and every mentioning line that also uses an add, rename,
remove, deprecate, or alias word. That is a heuristic, and `method.changelog` says so.

The block's own `status`: `unavailable` when the commands page cannot be read or the binary was
not, `broken` when no table rows parse, `degraded` when the changelog is unavailable or a binary
lane is not `ok`, else `ok`.

`docs_crosscheck.tools` is a nested block with a status of its own, which never changes the
parent's. `parse_tools_table` reads the ``| `Name` | text | permission |`` rows of the table headed
`| Tool | Description |` in `docs/en/tools-reference.md` and stops where it ends. Statuses:
`documented`, `undocumented`, `alias` (a docs row naming a binary tool's alias), `docs_only`. It is
`unavailable` without a `builtin_tools` lane or the page, `broken` with no rows, and `degraded`
when that lane is not `ok`. The sub-agents page lists built-ins as prose tabs, not a table, so
agents have no cross-check.

## When a build changes

Work the integrity block, not the symptom. `--self-check` prints each lane's status and names which
check failed, and each maps to one edit:

| Verdict | Cause | Fix |
|---|---|---|
| `builtin_commands` broken: canary commands absent | Source found but parsing yields little | Confirm `joined_bytes` looks right; if so the object shape changed, so re-derive from a known command |
| `bundled_skills` broken: registrar lookup failed | All three routes missed | Read the export shape around `registerBundledSkill` and add a fourth route |
| `plugin_backed` broken: canary absent | The `pluginName` field moved, or the object's `name` took a form `resolve_field` does not follow (2.1.318: `name:$gr`, an imported constant, which it follows) | Re-derive `extract_plugin_backed` from `security-review` |
| Several lanes break at once and one brace pair spans most of the source | Text joined between modules opened a brace or quote | Confirm each module still opens with `// @bun`; `build_brace_map` resets at those headers, so a pair crossing one means the header moved |
| Names imported from another module stay unresolved, and `export{X}` of that name is nowhere in the source | The exporting module is a run under the floor without a `// @bun` header at its start | Read the raw bytes around the binding; extend `MODULE_RUN_RE` to the new module opening |
| broken: joined region under 1 MB | Packer layout changed | Add the new marker to `BUNDLE_MARKERS`, or lower the floor after measuring it |
| `bundled_skills` degraded: unrecognized registrar export | A new registration path may exist | Inspect it; add to `KNOWN_REGISTRAR_EXPORTS` if it funnels into the known registrar, otherwise extract it |
| `bundled_skills` degraded: computed names unresolved | A binding shape the locality rule does not see | Report as a floor; extend `_KEBAB_BINDING_RE` only if the count grows |
| `bundled_skills` degraded: dynamic roster | A family registered in a loop or template over something other than a literal table | Acceptable; the names are enumerable only by running the binary |
| `builtin_commands` broken: yield collapses and one brace pair spans megabytes | The tokenizer desynced on a new syntax shape | Find the largest pairs in `build_brace_map`, read the text at the open brace, fix the tokenizer state that misread it |
| `bundled_workflows` broken: no push-site registrar | The registrar no longer pushes onto `bundledWorkflows` | Find where `deep-research` is registered and adapt `_workflow_registrars` |
| `bundled_workflows` broken: canary absent | The call shape changed | Read the `deep-research` call and adapt `extract_bundled_workflows` |
| `builtin_agents` broken: canary absent | The definition shape changed | Read the `general-purpose` definition and adapt `extract_builtin_agents` |
| `builtin_agents` degraded: roster not found | The roster function changed shape | Find where `general-purpose` is added to the list and adapt `_agent_roster` |
| `builtin_tools` broken: canary absent | Tools lost `maxResultSizeChars`, or `Bash`'s name constant moved | Read the `Bash` definition and adapt `extract_builtin_tools` or `resolve_tool_ident` |
| `builtin_tools` or `builtin_agents` degraded: unresolved names | A name constant the index does not see | Read the binding; widen `TOOL_NAME_RE` or `AGENT_NAME_RE` only for a real name shape |
| `builtin_plugins` broken: no registrar | The plugin map is no longer filled by `builtinPlugins.set(e.name,e)` | Find where `cc-plugin-sec-default` is stored and adapt `_PLUGIN_REGISTRAR_RE` |
| `builtin_plugins` degraded: loaded with no registration | A plugin module registers through a new shape | Read that plugin's module and adapt `_plugin_registrations` or `_merged_fields` |
| `builtin_plugins` degraded: a plugin's `partial` is non-empty | A component or field moved behind a form this reader does not follow | Read the named field in that plugin's module; extend `_plugin_skills`, `_plugin_manifest` or `_plugin_commands` |
| `integrity.undetermined` grows | A field moved behind a getter or a new indirection | Read one such field; extend `_scan` or `_resolve_chain` if the form is static |
| `docs_crosscheck` broken | The commands page restructured its table | Re-derive `_ROW_RE` and `_SECTION` from the page |
| `reader parser: broken`, modules do not parse | The build uses syntax the pinned acorn rejects | Bump acorn in `scripts/js/`'s lockfile; `--reader=regex` reads meanwhile |
| A spread list is `partial` under the parser and literal under `--reader=regex` | A hop, sink or whole-file load section 12 cannot rule out | Trace the array with the helper's `flow` and `sinks` ops; extend a rule only for a case that provably cannot change it |

After revalidating, bump `VALIDATED_AGAINST`. Leaving it stale is not a bug: every report then says
its counts are believed rather than verified, which is the honest state until someone checks.

## Cost

Reading and scanning the executable dominates. On 2.1.284 under WSL2: about 243 MB read once, the
region pass under 2 seconds, and about 11 seconds wall clock in all, including field resolution
and, with `--docs`, both fetches. On 2.1.285 with the agent and tool lanes, about 12 seconds for
`--binary-only`. The binding lookup puts the identifier before its boundary lookbehind: a pattern
that opens with a lookbehind loses the regex engine's literal-prefix scan, and at about 0.2 seconds
per lookup it tripled the run. The file is opened read-only and never executed.

`--reader=parser` adds parsing every module (about 4 seconds) and its lookups: on
2.1.284 to 2.1.287 under WSL2, about 26 to 28 seconds wall clock for `--binary-only` against 21
for `--reader=regex`, after a first run that installs the packages.
