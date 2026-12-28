# Mod authoring: writing a hooks module in a marketplace plugin

Owner doc for **how a plugin in this marketplace ships a mod**: a hooks module of function hooks
that Claude Code calls in its own process. Anthropic owns the mods API and its docs; this doc points
at them and keeps only the facts about this repository, or found by its probes, that they do not
state. [ADR 0052](../../docs/adr/0052-adopt-claude-code-mods.md) records why mods are
adopted for Claude-Code-native UI and telemetry surfaces under capability governance, the risk
accepted, and the rule for converting a plugin.

## Boundary

- **The API itself** (events, `$` methods, render sites, limits): the built-in `plugin-authoring`
  skill and the upstream pages below. This doc restates none of it.
- **How a mod's display looks** (which surface carries which message, rows, width, color,
  wording, the off switch): `/user-interface:design`, whose mod guidance builds on its terminal
  guidance (`NO_COLOR`, non-TTY output, plain-text fallbacks).
- **Settings hooks** (`hooks` in `hooks.json`): the `hook-*` conventions, starting with
  [hook-budget](hook-budget.md).
- **Three `hook-*` conventions also bind a mod**: what it tells Claude, by the frequency and
  phrasing rules of [hook-observability](hook-observability.md#text-a-hook-adds-for-the-model-frequency-and-phrasing);
  its telemetry, as [hook-telemetry](hook-telemetry.md) envelopes; and its process cost,
  under [hook-budget](hook-budget.md#mods-a-third-enforcement-form). Each records where a
  mod differs: the guard mods' lines and telemetry are a recorded exception in hook-observability,
  and a mod's budget is enforced by `claude plugin test` counts rather than strace.
- **Terms**: this doc uses the mods pages' words, "hook" for a mod's function and "settings
  hook" for the kind a settings file or `hooks.json` runs; see the note under the title of the
  [overview](https://code.claude.com/docs/en/plugins/mods/overview).

## Before writing or changing a mod

1. Load the built-in `plugin-authoring` skill. Claude Code regenerates it for each build, so it
   describes the build you run.
2. Read the upstream pages for the parts you touch, raw markdown at the page URL plus `.md`:
   [overview](https://code.claude.com/docs/en/plugins/mods/overview),
   [create](https://code.claude.com/docs/en/plugins/mods/create),
   [events](https://code.claude.com/docs/en/plugins/mods/events),
   [interface](https://code.claude.com/docs/en/plugins/mods/interface),
   [api](https://code.claude.com/docs/en/plugins/mods/api),
   [reference](https://code.claude.com/docs/en/plugins/mods/reference),
   [test](https://code.claude.com/docs/en/plugins/mods/test),
   [admin](https://code.claude.com/docs/en/plugins/mods/admin),
   [troubleshoot](https://code.claude.com/docs/en/plugins/mods/troubleshoot),
   [gallery](https://code.claude.com/docs/en/plugins/mods/gallery).
3. Run `claude plugin validate` on the plugin; its `hooks:` and `calls:` lines show what the module
   hooks and which `$` methods it calls.
4. A mod Claude writes in the session's dev-mods folder hot-reloads after the enable prompt; see
   [create: ask Claude for a mod](https://code.claude.com/docs/en/plugins/mods/create#ask-claude-for-a-mod).
5. To change an existing mod, start Claude with `--plugin-dir` on the mod's directory so edits
   reload in the same session; see
   [create: change a mod with Claude](https://code.claude.com/docs/en/plugins/mods/create#change-a-mod-with-claude).

- **Pointer**: for which source wins when a page and the per-build types disagree, see
  [create: get the types for your build](https://code.claude.com/docs/en/plugins/mods/create#get-the-types-for-your-build);
  for the `hooks:` and `calls:` lines, see
  [create: check what Claude Code reads from your mod](https://code.claude.com/docs/en/plugins/mods/create#check-what-claude-code-reads-from-your-mod).

Read Anthropic's maintained mods for working examples before writing your own. Reusing playground
code needs its [license](https://github.com/anthropics/claude-code-playground/blob/main/LICENSE) terms
met; read and cite the built-in mods, never copy them
([license](https://github.com/anthropics/claude-code/blob/main/LICENSE.md)).

- **Pointer**: for sample mods, see the
  [playground `claude-code/mods`](https://github.com/anthropics/claude-code-playground/tree/569c5283d9a0a7ee7938df85bb32e4f48cbb8c86/claude-code/mods)
  samples
  ([Token Weather](https://github.com/anthropics/claude-code-playground/tree/569c5283d9a0a7ee7938df85bb32e4f48cbb8c86/claude-code/mods/token-weather),
  [Blast Radius](https://github.com/anthropics/claude-code-playground/tree/569c5283d9a0a7ee7938df85bb32e4f48cbb8c86/claude-code/mods/blast-radius),
  [Replay Theater](https://github.com/anthropics/claude-code-playground/tree/569c5283d9a0a7ee7938df85bb32e4f48cbb8c86/claude-code/mods/replay-theater));
  for built-in mods, see
  [`mods/diff`](https://github.com/anthropics/claude-code/tree/dd6bee38458cc3e6dc5f2b16eca1f0f364619ad8/mods/diff)
  and
  [`mods/agents-md`](https://github.com/anthropics/claude-code/tree/dd6bee38458cc3e6dc5f2b16eca1f0f364619ad8/mods/agents-md).
- **As of**: 2026-10-17, Claude Code 2.1.302 (playground `569c5283d9a0`, claude-code `dd6bee38458c`)
- **Recheck trigger**: a pinned directory is renamed or removed upstream, or either repository
  changes its license.

Before loading a mod this repository did not write, a sample mod included, run
`claude plugin validate` on its directory and read what its `hooks:` and `calls:` lines let it do.
For mods already installed, `/harness-ops:audit-mod-posture` lists what each one on the machine
hooks and calls, and whether the built-in guard is seated. After installing or updating a mod from the shell while a session is open, follow the reload
step upstream gives for that case.

- **Pointer**: for what a loaded mod can reach, see
  [overview: what a mod can reach](https://code.claude.com/docs/en/plugins/mods/overview#what-a-mod-can-reach);
  for listing hooks and calls before loading, see
  [overview: list what a mod does before you install one](https://code.claude.com/docs/en/plugins/mods/overview#list-what-a-mod-does-before-you-install-one);
  for what each `calls:` entry means, see
  [admin: review what a mod can do](https://code.claude.com/docs/en/plugins/mods/admin#review-what-a-mod-can-do);
  for the reload after a shell-side install or update, see
  [overview: install or update a mod](https://code.claude.com/docs/en/plugins/mods/overview#install-or-update-a-mod).

## Mod, settings hook, or skill

Choose from upstream's comparison table. Prefer a mod where it does natively what a plugin would
otherwise do through a workaround, such as a status-line script that writes a file for a hook to
read.

- **Pointer**: see
  [overview: compare mods, settings hooks, skills, and MCP servers](https://code.claude.com/docs/en/plugins/mods/overview#compare-mods-settings-hooks-skills-and-mcp-servers).

## Where a mod runs and how it is switched off

State in the plugin's README which session types it was tested in. A plugin with `PreToolUse`
settings hooks says in its README what a loaded mod can do to those hooks, and
links the two events sections below for the detail. Setting `CLAUDE_CODE_PLUGIN_DIRS` in
`~/.claude/settings.json` to load a mod in the Desktop app is a user-scope change and needs the
user's approval.

- **Pointer**: for session types, see
  [overview: where mods run](https://code.claude.com/docs/en/plugins/mods/overview#where-mods-run);
  for switches and the minimum version, see
  [overview: turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off);
  for settings hooks in the chain, see
  [events: where settings hooks run in the order](https://code.claude.com/docs/en/plugins/mods/events#where-settings-hooks-run-in-the-order)
  and
  [events: approve or refuse a tool call before the user is asked](https://code.claude.com/docs/en/plugins/mods/events#approve-or-refuse-a-tool-call-before-the-user-is-asked);
  for `CLAUDE_CODE_PLUGIN_DIRS`, see
  [reference: settings and environment variables](https://code.claude.com/docs/en/plugins/mods/reference#settings-and-environment-variables).
- **As of**: 2026-10-03, Claude Code 2.1.288. `--bg` sessions and the Desktop app were not probed.
- **Recheck trigger**: the where-mods-run table changes a row, the minimum version changes, or the
  settings-hooks section changes where plugin `PreToolUse` hooks run.

When a mod passes `claude plugin test` and does nothing, check, through the pointers below, the
switches for installed and built-in mods, the organization's mod policy and the built-in guard's
messages before debugging the mod.

- **Pointer**: for built-in mods and how each is switched off, see
  [overview: mods built into Claude Code](https://code.claude.com/docs/en/plugins/mods/overview#mods-built-into-claude-code);
  for the policy `claude plugin test` does not report, see
  [troubleshoot: check whether mods can load](https://code.claude.com/docs/en/plugins/mods/troubleshoot#check-whether-mods-can-load)
  and
  [admin: allow only your organization's mods](https://code.claude.com/docs/en/plugins/mods/admin#allow-only-your-organization%E2%80%99s-mods);
  for the guard's messages, see
  [troubleshoot: messages from the built-in guard](https://code.claude.com/docs/en/plugins/mods/troubleshoot#messages-from-the-built-in-guard).

## Packaging in this repository

- One mod per plugin, in the plugin whose feature it serves: Claude Code loads one hooks module per
  plugin, and the plugin's `/plugin` switch is the mod's switch. A feature that must switch off on
  its own is its own plugin. Each optional feature inside a mod gets a `userConfig` option with a
  default; an interface feature also gets a show/hide command.
- Support nothing older than the floor: no shims, stubs or compatibility paths for older builds.
- Lay out the plugin as the reference page's files table says. Commit the root `tsconfig.json`
  Claude Code writes; never commit `.claude-plugin/types/`.
- The floor's home is `engines["claude-code"]` in `.claude-plugin/plugin.json`: `">=2.1.287"`, or
  a higher floor the mod needs. The README names the floor and the version tested against.
- Claude Code reads `engines` only from 2.1.323, so a build from 2.1.76 below the floor still
  installs and loads the plugin; 2.0.15 through 2.1.75 refuse the manifest. A plugin that checks
  the floor at runtime keeps `detect.version.min` on the `prerequisites.json` entry that detects
  `claude`, which the shared prerequisites checker reads, equal to the `engines` floor.
- `scripts/validate-plugins.sh` runs `claude plugin validate --json` on every plugin, then
  `scripts/test-plugin-mods.sh`, which runs `claude plugin test` on every plugin whose `hooks.json`
  names `modules`. That script fails a plugin whose `hooks/` holds a `register.*` file while its
  `hooks.json` names no `modules`, and a mod plugin whose `plugin.json` declares no
  `engines["claude-code"]` or one other than `">="` that `prerequisites.json` floor. CI runs
  it with the latest release.

- **Pointer**: for the files, see
  [reference: files](https://code.claude.com/docs/en/plugins/mods/reference#files); for names
  `validate` refuses and the tested-version note, see
  [create: share your mod](https://code.claude.com/docs/en/plugins/mods/create#share-your-mod);
  for `engines`, the version that reads it, and the older versions that refuse a manifest with it,
  see the `engines` row of
  [manifest reference: fields](https://code.claude.com/docs/en/plugins/manifest-reference#fields).
- **As of**: 2026-11-21, Claude Code 2.1.329. The 2.1.323 changelog entry says a plugin outside its
  range is not installed, updated or loaded, and install and update pick the newest version that
  fits.
- **Recheck trigger**: the `engines` row changes the version that reads it or what happens outside
  the range.

## The mod gate

`scripts/validate-plugins.sh` checks every mod against
[`mod-policy.json`](../../scripts/plugin-mod-gate/mod-policy.json), and each failure names its fix.
This section is the one explanation of that policy; the file is its data.

- **Restricted uses** (`restricted`): `$` calls, hooks and hosts that reach the network, start a
  program, change files, start a model turn, or override a tool call or policy decision. Model calls
  count as network use, because they send the session's content on its credentials. Changing files is
  `fs.write`, `fs.rename`, `fs.remove` and `fs.copy`; reading them is unrestricted. Calls that change
  the environment, configuration, settings, plugins or version-control state (`env.set`,
  `env.delete`, `config.*`, `settings.write`, `plugin.*`, `vcs.*`) count as policy decision
  overrides; reading with `env.get` or `settings.read` is unrestricted as a call. The
  `$.prompt.submit`, `$.command.run` and `$.session.compact` calls start a model turn or can; the
  `reason` of a mod that makes one says what sets it off. A call and a hook of the same name are approved apart: a
  `command.run` hook answers the mod's own command and is unrestricted. `audio.play` of the plugin's
  own file is unrestricted; with a URL, the host it names is not, and a host `validate` cannot read is
  `unresolved:audio.play`.
- **Unrestricted uses** (`unrestricted`): the `$` calls and hooks any mod may use without an entry. A
  call or hook that neither list names fails until a reviewer classifies it under `restricted` or
  `unrestricted`, so one a release adds is refused by default.
- **Reviewed exceptions** (`mods`): a mod that needs a restricted use has an entry listing each exact
  name and a `reason`. A name that nothing uses any more fails. A shipped mod without an entry uses
  nothing restricted, so its first restricted use needs a review.
- **Protected guards** (`guardPlugins`): plugins with a settings hook on an event that can refuse an
  action (`settingsGuardEvents`). They may not ship a mod, even when the change also removes the
  settings hook. A plugin that gains such a hook must be listed, and one that loses its last must be
  unlisted by a reviewer. A mod plugin that keeps such hooks lists their events under
  `settingsGuards`. Only a handler with its required fields, of a type that can refuse
  on that event, counts as a hook; a command handler with `async` or `asyncRewake` set to `true` runs
  in the background and cannot refuse, so it does not.

The gate reads each plugin as shipped, with its bundled files: when any bundle manifest, the legacy
`scripts/shared-copies.txt` included, has an entry, every plugin is validated from the assembled tree,
and one missing there fails. It refuses a hooks file outside the plugin or behind a symbolic link. Each
`.claude-plugin/marketplace.json` entry must resolve to `plugins/<name>`, as a relative path or a
`git-subdir` of this repository's `dist` branch, and carry no `hooks` field, because the plugin checks
read neither another source nor that field. The
guard checks need no `claude`, so `scripts/check-affected.sh` runs them on every change without it.
From `claude plugin validate --json` it reads the `modules[].uses` and `hooks[]` fields, not the
`hooks:` and `calls:` prose lines. A missing, malformed or failed report fails the
mod, and so does one without `strict: true` or whose `target` is another plugin. Declare
`modules` only in `hooks/hooks.json`: `validate` reports success and no modules for one declared
inline in `plugin.json`, so the gate fails it.

- **Pointer**: for the events that can block, see
  [hooks: exit code 2 behavior per event](https://code.claude.com/docs/en/hooks#exit-code-2-behavior-per-event);
  for handler types and their required fields, see
  [hooks: hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields); for the
  handler types each event runs, see
  [hooks: prompt-based hooks](https://code.claude.com/docs/en/hooks#prompt-based-hooks) and
  [hooks: response schema](https://code.claude.com/docs/en/hooks#response-schema); for
  background handlers, see
  [hooks: run hooks in the background](https://code.claude.com/docs/en/hooks#run-hooks-in-the-background);
  for the `$.fs` methods, see the
  [mods type declarations](https://github.com/anthropics/claude-code/blob/main/mods/types/claude-code.d.ts);
  for the report, see
  [CLI reference: JSON validation report](https://code.claude.com/docs/en/plugins/cli-reference#json-validation-report);
  for calls that start a turn, see
  [api: start a turn from a background job](https://code.claude.com/docs/en/plugins/mods/api#start-a-turn-from-a-background-job).
- **As of**: 2026-12-27, Claude Code 2.1.358.
- **Recheck trigger**: the gate reports that those fields are missing, that table changes a "Can
  block?" row, a handler type is added, or a release adds a `$` method or event that reaches the
  network, starts a program or a model turn, or decides a tool call.

## Before relying on `$.process` or `session.start`

A mod that starts programs or restores state at session start reads the `process` doc comment and
the `session.start` sections below first, for the surfaces `$.process` is declared on and the
commands after which `session.start` does not fire again.

- **Pointer**: for `$.process`, see the doc comment on `process` in
  [`mods/types/claude-code.d.ts`](https://github.com/anthropics/claude-code/blob/main/mods/types/claude-code.d.ts)
  (the build's own `.claude-plugin/types/claude-code/index.d.ts` carries the same comment); for
  `session.start`, see
  [reference: session](https://code.claude.com/docs/en/plugins/mods/reference#session) and
  [interface: load a saved value again after `/clear`](https://code.claude.com/docs/en/plugins/mods/interface#load-a-saved-value-again-after-clear).

## The `tool.call` context rule

A `tool.call` hook that adds context appends to what `next` returned:
`context: [...(result.context ?? []), line]`. Returning `context: [line]` makes the engine skip that
hook's answer and log `hook failed closed` whenever a mod below it attached a line, so the line is
lost. The types state only that `context` is kept whole from `next`; neither the types nor the docs
state the consequence. The evidence for it is
[E9](../../docs/upstream/claude-code-mods/experiments.md#e9-two-mods-adding-toolcall-context-2026-10-03).

- **Pointer**: for "Kept whole from `next`", see the doc comment on the `tool.call` result's
  `context` in
  [`mods/types/claude-code.d.ts`](https://github.com/anthropics/claude-code/blob/main/mods/types/claude-code.d.ts).
- **As of**: 2026-10-03, Claude Code 2.1.288 (the public types file's first line names 2.1.277)
- **Recheck trigger**: re-run E9 on a release whose types change that comment, or when a docs page
  states the consequence.

## When a mod does nothing or misbehaves

Look up a log, toast or refusal line by its text on the troubleshoot page, whose headings are those
texts. A mod in this repository writes its own diagnostics to the debug log, not the transcript,
which carries only lines a reader acts on
([hook-observability](hook-observability.md#text-a-hook-adds-for-the-model-frequency-and-phrasing)).
Then check, through the pointers below, the debug log, where and when the mod registers an agent,
and what it does after the user stops a turn. A load problem that is not specific to mods
goes to the plugin troubleshooting page.

- **Pointer**: for the debug log, see
  [troubleshoot: read the debug log](https://code.claude.com/docs/en/plugins/mods/troubleshoot#read-the-debug-log)
  and, for writing to it,
  [api: show something without starting a turn](https://code.claude.com/docs/en/plugins/mods/api#show-something-without-starting-a-turn);
  for agent registration, see
  [troubleshoot: `$.agent.register refused`](https://code.claude.com/docs/en/plugins/mods/troubleshoot#$-agent-register-refused-the-hooks-module-that-made-the-call-is-no-longer-loaded);
  for work after an interrupt, see
  [api: calls and background work after the user interrupts a turn](https://code.claude.com/docs/en/plugins/mods/api#calls-and-background-work-after-the-user-interrupts-a-turn)
  and
  [troubleshoot: a toast appears after a turn is stopped](https://code.claude.com/docs/en/plugins/mods/troubleshoot#a-toast-appears-after-a-turn-is-stopped);
  for the line a failing hook leaves, see
  [events: handle a hook that fails](https://code.claude.com/docs/en/plugins/mods/events#handle-a-hook-that-fails);
  for plugin load problems, see
  [troubleshoot plugins](https://code.claude.com/docs/en/plugins/troubleshooting).

## Named readers

Read by plugin and hook authors, `docs/plugin-philosophy.md`, `docs/conventions/session-flow.md`, and `lib/references/hook-observability.md`.
