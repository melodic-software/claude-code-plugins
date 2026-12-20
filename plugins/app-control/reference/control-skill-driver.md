# Control skill driver, config and safety

Companion to [`control-skill.md`](control-skill.md) (hub, launch model, Ready, Capture, Mask,
feature files, lessons, shared items and size budget). Together they define the contract a
`control-<app>` skill follows.

## Contents

- [Steps files](#steps-files)
- [Driver commands](#driver-commands)
- [Writing the driver CLI](#writing-the-driver-cli)
- [Config](#config)
- [Environments](#environments)
- [Integrated apps](#integrated-apps)
- [Safety floors](#safety-floors)

## Steps files

A feature may keep its Drive steps in a machine-readable steps file in its own folder, or in
`shared/` when two or more features use it. The format, the file name and the field names are the
project's choice; the contract fixes only what they mean. The feature's `## Drive` names the file,
and its prose names steps by id and never repeats a selector the file holds. Every step holds a
result: what a user should observe once it runs, with the meaning [Drive steps](control-skill.md#drive-steps)
gives it. The proof step belongs to the list a run expands to, not to each file: it is the last
step before the finally steps, kept in the feature's own steps file, so an included file needs
none. In the file it is a step with an id, a result and the capture kinds that show the end state,
and no action or command: the run performs nothing for it and reports it by its id, with the
captures it names, after the steps before it have run. A feature whose steps
include a `shared/` item names `shared/<item>` in its feature file, which is how Shared items counts
its users.

- **Step ids.** Every step has an id made of letters, digits, `-` and `_` only, prefix included,
  unique among all the steps a run expands to, includes included, and among all the steps in this
  control skill's own steps files. The prose and the evidence file names name a step by its
  expanded id; a write grant names it by its id in the owning file, without a prefix, per the
  Write grants floor. A repeated id, or one with any other character, stops the run before
  anything starts, naming the id.
- **Includes.** A step list can include another steps file of this control skill or of an
  integrated app's ([Integrated apps](#integrated-apps)), which expands in place. The included
  file's real path must sit inside the directory of the control skill that owns it; one outside it
  stops the run. An include can carry:
  - `prefix`: put before every included step id, so one file can be included twice with unique
    ids. Two includes of one file without different prefixes repeat ids and stop the run. A
    sign-in file included twice for one account is two attempts under the Sign-in floor.
  - `with`: values that replace the included file's parameters for this include only. A name the
    included file does not declare stops the run. A credential stays a variable name, never a
    value.
  - `kind`: added to every included step, such as `write` or `send`, so the safety floors treat
    each one so. It adds to a step's own kind and never removes one. The run passes it to each
    included step's `cli/` command as `--kind <kind>`, and blocks an included step that is not a
    `cli:` step when the include adds `write` or `send`, since no CLI can hold it to that kind.
  - `finally`: the included steps are finally steps.
- **Finally steps.** A failed step ends the steps that are not finally steps. Finally steps run
  after the others, in order, whether or not a step before them failed; they are where a write's
  reset goes. Every finally step runs even when an earlier one
  fails, and each failure is reported beside the one that came first, never in its place. The
  safety floors apply to them as to any step, and a refusal (exit 4) is reported, not retried. A
  failed sign-in ends the other steps the same way; a finally step that would sign in again for
  that account is refused under the Sign-in floor and reported as blocked.
- **Optional steps.** An optional step is for a prompt or screen that appears on some runs only.
  When its target is absent, the step is recorded as skipped and the run goes on; no retry and no
  wait stands in for it. When its target is present, it runs and can fail like any other step.

## Driver commands

An optional `cli/` directory holds the project's own driver commands.

Each section is a pointer or a command, never a copied recipe: a recipe lives in one place and the
section names it.

## Writing the driver CLI

Guidance for whoever writes `cli/`. When `/developer-experience:build-cli` is enabled, write the
CLI through it. Otherwise write a script in the language the repository already uses, with a
`cli/README.md` listing each command, its flags and its exit codes. Either way the CLI:

- prints one JSON document on stdout under `--json`, naming the environment it ran against, and
  progress on stderr;
- rejects an unknown flag, a repeated step id, or an app, environment or feature id that does not
  exist, before it starts anything; a write whose `--step` key has no grant is refused by the
  Write grants floor, not rejected here;
- records the app's own pid, not a wrapper shell's;
- reads its settings through the Config layers below and reports each value's layer, and has a
  `config` command that changes nothing and prints each value with its layer;
- enforces the Safety floors below, all but the per-run sign-in count, which the caller keeps;
- accepts `--kind write` and `--kind send` on every command, which only tightens: the command is
  then held to that kind's floors as well as its own;
- loads code only from inside its control-skill folder, plus dependencies pinned by a lockfile
  inside that folder that carries an integrity hash for each and names no file, path or link
  dependency. It installs them outside the folder, into a new directory for each run, with the
  ecosystem's frozen install, which checks every hash (the install form in
  `docs/contracts/on-demand-dependencies/README.md` in the marketplace repository); an install
  kept between runs is code the pin check never sees;
- writes nothing inside its control-skill folder (no installed dependencies, bytecode, caches or
  temp files), and turns bytecode off itself before it loads any code, so the folder stays exactly
  the pinned tree and the untracked check in
  [Integrated apps](#integrated-apps) (Checkout off the pin) does not stop a second run.

So agents can use it well, the CLI also has these traits, which create writes and
`/app-control:map check` does not require:

- a few composable commands, each doing real work, rather than many thin ones;
- `--dry-run` on every command that writes or sends: it checks its arguments and the floors as a
  real run would, prints what it would do, and does nothing. A dry run sits beside the
  [Safety floors](#safety-floors) and the Write grants, never in place of them: it grants no write,
  lifts no floor, and a command a floor refuses is refused under `--dry-run` too (exit 4). A dry
  run is trusted only once a run was seen to change nothing, since some still touch the network
  or open a browser: `cli/README.md` marks each command's dry run `trusted`, naming the run or test
  that showed it and what it watched stay unchanged (files, network calls, git refs, processes),
  or else `untrusted`. How to watch one is `/testing:run-e2e`'s "Watch what a dry run touches". A
  caller runs an `untrusted` dry run only where the real command may run;
- subcommands that reveal features gradually: `--help` lists the commands one line each, and
  `<command> --help` gives that command's flags;
- error messages that say what to do instead, such as the flag to add or the command to run first;
- rich `--help` text on every command: its flags, what it does and its exit codes.

Basis: the traits of a CLI agents use well in
<https://github.com/cursor/plugins/blob/main/pstack/docs/guide/06-verify-and-ship.md> (read
2026-11-13), all but its machine-readable output, which `--json` above already covers. The
dry-run trust mark: the Evidence rules of
<https://github.com/cursor/plugins/blob/main/pstack/skills/create-verification-skill/SKILL.md>
(read 2026-11-15).

A feature whose `## Drive` has a step that sends to anyone, signs in, or writes to an environment
or external system needs `cli/`: each such step is a `cli/` command, never a click or a raw request
written into the step. A control skill with such a step and no `cli/` is incomplete.

## Config

A control skill's settings sit in `config/`, read in this order, each layer overriding the one
before it:

1. `config/defaults.json`, committed: the team's values.
2. `config/local.json`, ignored by version control through `config/.gitignore`: one person's
   values.
3. Environment variables.
4. Flags on the driver command.

A run reports each value with the layer it came from. Credentials always come from environment
variables: config names the variable, never the secret, and the CLI accepts no credential from
`config/local.json` or a flag. A run reports a credential as its variable name, its layer and
`set` or `unset`, never its value. Sign-in is a CLI command, `sign-in <account>`, that reads the
variable inside its own process. The contract fixes these fields; a project adds its own beside
them:

| Field | Holds |
|---|---|
| `environment` | The environment a run targets, by name; any layer may select one |
| `environments` | The environment entries, committed only, per [Environments](#environments) |
| `checkouts` | Per integrated app in another repository, the path of its local checkout, per [Integrated apps](#integrated-apps) |
| `pins` | Per integrated app in another repository, the full commit id its checkout must hold, committed only, per [Integrated apps](#integrated-apps) |
| `timeouts` | How long launch, ready and each step may take |
| `budgets` | Per feature id, per measure a feature's `Budget:` line names, the threshold, in the unit the measure's name carries, per [Feature files](control-skill.md#feature-files) |
| `credentials` | Per account, the names of the environment variables that hold its credentials |
| `safety` | The floors below |
| `pluginDir` | For a control skill that drives Claude Code: the plugin directory under test |

## Environments

An environment's targets come only from committed config: the `environments` field of
`config/defaults.json` at HEAD, read the way Safety floors reads it. The local, environment and
flag layers may select an environment by name through `environment`, never add or redefine one.
`environments` and `pins` are committed-only fields: a local, environment or flag layer that sets
either, or any field inside one (an entry's `writes`, `systems` and `sources` included), makes the CLI do nothing and exit 4, printing the layer and the
field, and `config` exits 4 the same way. Selecting a name that is not an entry at HEAD is an
unknown environment id.

Each entry, keyed by the name the team gave it, may hold:

| Field | Holds |
|---|---|
| `url` | Where the app answers in this environment |
| `services` | Per dependency service a journey crosses: its `url` and an optional read-only `ready` command, or `app` and `environment` naming an integrated app's environment, whose `url` is the service's url and whose ready check is that app's `## Ready` filled with that url |
| `extends` | Another entry in the same file whose fields this one starts from; its own fields replace them one by one, and `services` and `sources` merge by name |
| `writes` | Per write, keyed by step id (or `cli/` command for a feature without a steps file), the key the caller passes as `--step` per the Write grants floor: `never`, `attended` or `unattended`. A write not listed has no grant |
| `systems` | Per external system a step writes to in this environment, by name: a `writes` map of the same shape |
| `sources` | Per data source an agent can reach in this environment, by name: its `kind`, `where` and `read` level, and its optional `credential`, `grants` and `data`, per [Data sources](#data-sources) |
| `production` | `true` marks the environment production, per the Production floor |

An `extends` naming no entry, or a chain that loops, is rejected before anything starts. An entry
that extends a production entry is production too; it cannot clear the mark.

### Data sources

A data source is where an agent reads what the app did in an environment, or what people said
about it. Each `sources` entry holds:

- `kind`: `logs`, `telemetry`, `database`, `tracker` (the work-item tracker that holds the app's
  reported defects), `errors` (the error reporter) or `conversations` (meeting transcripts, call
  notes, support chats);
- `where`: how to read it, as a path, a url or a read-only command;
- `read`: when a run may read it, on the same three levels as a write grant: `never`; `attended`,
  only with a person present in this session; `unattended`, with no one present too. An entry with
  no `read` reads as `never`.

An entry read with a credential also holds:

- `credential`: the name of the environment variable that holds it, per [Config](#config), never
  the secret;
- `grants`: how the credential's read-only grants were shown: a read-only command the consumer
  supplies that lists what the credential may do in the store and exits 0 only when it may change
  nothing; or `full-user-access` for a source that offers no scope control, where the credential
  carries everything its user may do and no read-only grant exists to show.

An entry may also hold `data`: the data category the source exposes, who may read it, and a
reference to the review that decided both (`category`, `readers`, `review`). The control skill
records that review; it does not perform it.

An entry with `grants: full-user-access`, with or without a `credential` (a signed-in session
counts), or with a `credential` and no `grants` or a `grants` command that does not exit 0, is
capped at `attended` whatever its `read` says, and ready names which of
the three applies. Basis: a read-only rule enforced only in the
agent's tool can be bypassed by the text the agent sends, so the guarantee rests on the store's
own grants, the stance ADR 0086 in the marketplace repository takes for its read tier.

An environment's sources are those left once `extends` is resolved, inherited ones included. Each of
the five kinds other than `conversations` with no entry there is missing, the tracker and the
error reporter included; `conversations` is optional, listed when an environment has one and never
reported missing. `/app-control:drive ready` reports each
environment's sources with their read levels, each `credential` by variable name, each `data` field
and each cap, and lists the missing kinds. It runs each `grants` command where the entry's `read`
level allows a read in this run and reports its exit, or `not run` with that level; that command shows grants, not the source's
contents, and ready reads none of the sources. A caller reads a source only through its `where`
and only at its level after the cap. `/app-control:map` create and refresh write the entries;
`never` is the safe level, and only a person sets another.

A `## Launch` or `## Ready` command names these urls by placeholder: `<environment url>` for the
selected entry's `url`, `<<service> service url>` for a dependency service's. The run splits the
command into arguments first, fills each placeholder as exactly one argument, and runs the command
without a shell. The value must parse as an `http` or `https` URL and hold no whitespace, no
control character and none of `$`, `` ` ``, `'`, `"`, `\`, `;`, `|`, `<`, `>`, `&`, `(`, `)`, `%`
and `^`; a value that does not, or a placeholder that is not a whole argument, stops the run
before it launches anything, naming the placeholder and the value. A command with a placeholder
whose program is a `.cmd` or `.bat` file stops the run the same way, since Windows runs those
through a shell.

A `## Launch` command may also name `<changed files>`, such as to pass a diff to a `cli/` command
that loads the plugin folders those files sit in. It is a whole argument that expands to one
argument per changed file, read from the `affected.json` an earlier `/app-control:drive affected`
wrote into the same run directory: its features' `matched_files` and its `unmatched_files`, each a
path relative to the repository root, each once, and only those that exist in this checkout. With
none left it expands to no argument. A path that is absolute, has a `..` segment, starts with `-`
or holds a character the url rule above refuses stops the run before launch, naming the
placeholder and the path, and so does a `<changed files>` with no `affected.json` in the run
directory.

## Integrated apps

An integrated app is a system whose pages a journey crosses, such as a separate identity server.
It gets its own control skill, in the repository that builds it, owning its steps, Launch and
environments; this control skill never copies them. A journey belongs to the control skill of the
app where the user starts and ends it: the pages it crosses in an integrated app are steps that
app's control skill owns, included by reference. Every service the journey depends on, each
integrated app included, is a dependency service in the selected environment's `services`
([Environments](#environments)): a precondition the run's Ready checks before driving. The hub
lists each integrated app above the sections:

```text
- <app> | control-<app> | repository: <repository, or this one>
```

- **Include by reference.** A steps-file include names `<app>:<path>`, a steps file inside that
  app's control skill, and expands as any include does. An included `cli:` step runs the owning
  app's `cli/`, from its checkout, with that app's config layers, never this control skill's, and
  with an environment holding only `PATH`, `HOME`, the locale variables (`LANG`, `LC_*`),
  `GIT_NO_REPLACE_OBJECTS=1` and the credential variables that app's committed config names,
  leaving out any name this control skill's own `credentials` lists and any of `PATH`, `HOME`,
  `BASH_ENV`, `NODE_OPTIONS`, `LD_*`, `DYLD_*`, `PYTHON*` and `GIT_*`. The run passes it `--environment` with
  the `environment` of the selected entry's service for that app, stops before launching when no
  such service exists, and stops when the command's `--json` names another environment.
- **Checkout.** For an app in another repository, `checkouts.<app>` holds the path of its local
  checkout, relative to the project directory the Hub index's `sources` resolve against. It is
  one person's value, from any layer; it says where code is, not where an environment is, so the
  committed-only rule above does not apply.
- **Pin.** For the same app, `pins.<app>` in this control skill's committed config holds the full
  commit id (40 or 64 lowercase hex characters) of that app's control skill this one was written
  against; a ref name or a short id is not a pin. `/app-control:map` writes a pin only after
  `git -C <checkout> fetch <the hub line's repository URL> HEAD` and
  `git -C <checkout> merge-base --is-ancestor <sha> FETCH_HEAD` show the commit is on that
  repository's default branch, and reports the commit's subject; that fetch may write the
  checkout's objects and `FETCH_HEAD`, nothing else.
  That app's environments, floors and `writes` are read from its own committed config at the pin,
  `git -C <checkout> show <sha>:.claude/skills/control-<app>/config/defaults.json`.
- **Missing checkout.** When the setting is unset, its path does not exist, or the path holds no
  `.claude/skills/control-<app>/SKILL.md`, the run stops before launching anything and prints the
  setting's name and the repository to clone.
- **Checkout off the pin.** After that check, before launching anything, and again right before
  each included `cli:` call, before launching that app and before running its `## Ready`, the run
  stops unless all of these hold
  for `<dir>`, that app's `.claude/skills/control-<app>/`:
  - `pins.<app>` is set at HEAD and is 40 or 64 lowercase hex characters, checked before any git
    command;
  - `git cat-file -e <sha>^{commit}` succeeds;
  - `git diff --quiet <sha> HEAD -- <dir>` exits 0, so that app's CLI, which reads its floors at
    its own HEAD, reads the pinned ones;
  - every entry `git ls-files -v -- <dir>` prints is tagged `H`, so no skip-worktree,
    assume-unchanged or other index flag hides a change;
  - every path in `git ls-tree -r <sha> -- <dir>` exists, and every file found by walking `<dir>`
    is that app's `config/local.json` or a path in that tree whose `git hash-object --no-filters`
    equals the tree's blob id, as is or after turning CRLF into LF (the only normalization); a
    symlink must equal the tree's link text and resolve inside `<dir>`;
  - no path in `<dir>` has a `filter` attribute (`git check-attr filter`).

  Each git command runs as `git --no-replace-objects -C <checkout> -c core.fsmonitor=false`, with
  every `GIT_*` environment variable unset and `--end-of-options` before a revision. The check
  trusts the checkout's object store: it proves the folder equals the pinned commit as that store
  records it. When `pins.<app>` is unset
  the run prints the setting's name and to commit `pins.<app>`, for example through
  `/app-control:map`; otherwise it prints the setting's name, the pinned SHA and
  `fetch or check out`. The run passes no revision to that app's CLI; this check is what makes its
  config, floors, steps and `cli/` the pinned ones. [`scripts/verify_pin.py`](../scripts/verify_pin.py)
  implements this check. `python3 -I scripts/verify_pin.py <checkout> <app> <sha>`, where `<sha>`
  is `pins.<app>` at HEAD or an empty string when it is unset, exits 0 when every condition holds
  and otherwise exits non-zero, printing the message above and the condition that failed.
- **Floors.** An included step runs under the owning app's committed floors, enforced by its CLI.
  This control skill cannot loosen them, and tightens an included step only through the include's
  `kind` or by not including it. The caller's per-run sign-in count spans both apps.
- **Launch.** When the selected environment runs the integrated app locally, the run launches it
  with that app's Launch and stops it at cleanup, keeping one launch record and one log per app.
  This control skill's Launch takes the app's url through a `<<service> service url>` placeholder,
  filled per [Environments](#environments).

## Safety floors

Each floor ships at its safe value, and the CLI carries those values itself. Only committed config
loosens a floor. Committed means the content of `config/defaults.json` tracked at HEAD, read with
`git show HEAD:<control skill dir>/config/defaults.json`: a loosening present only in the working
tree, and every floor while the file is not yet tracked at HEAD, stays at the safe value.
`config/local.json`, environment variables and flags only tighten a floor; the two caller
attestations below, `--attended` and `--yes`, are the only flags that lift one.

Before each command that sends, signs in or writes, the CLI applies the floors. A loosening from
the local, environment or flag layer, or a step a floor forbids, makes the command do nothing and
exit 4, printing the floor, the layer and the value it refused; `config` exits 4 the same way. A
caller reads exit 4 as refused by a floor, never as a failure to retry.

- **Recipients.** Each side-effect channel (mail, SMS, chat, webhook) has an allowlist, empty by
  default. A send command refuses any recipient not on it, so the run stops at the form and never
  presses send.
- **Sign-in.** One attempt per account per run. `sign-in <account>` makes one attempt per call and
  never retries inside itself; a failure exits non-zero. Only committed config allows more attempts
  for an account. The CLI keeps no state between calls, so the caller that owns the run (whatever runs the
  feature's `## Drive` steps) keeps the per-run count: it calls `sign-in` for an account at most once, and a failed attempt stops the run,
  with no switch to another account.
- **Write grants.** Every write command takes `--step <id>`. Each key binds to one command: a
  step id to that step's `cli:` command in the control skill's own steps files at HEAD
  (`git show HEAD:`), and a key naming no step only to the `cli/` command of that name. No step id
  equals a `cli/` command name, and a step's `cli:` holds none of the reserved flags
  `--environment`, `--step`, `--kind`, `--json`, `--attended` and `--yes`. A binding matches the
  command being run when, leaving out the reserved flags and their values, every other argument
  matches in count and order, a `{parameter}` matching any one argument that does not start with
  `-`. The CLI refuses unless the `--step` key is listed in the committed `writes` of the selected
  environment, or of the `systems` entry it writes to, and its binding matches; it then applies
  the strictest grant among every listed key whose binding matches (`never`, then `attended`,
  then `unattended`). A missing, unknown or unlisted `--step`, a binding that does not match,
  `never`, and `attended` without `--attended` are refused.
- **Production.** An environment marked `production: true` in committed config is read-only. A
  write to it runs only when committed config grants that write's `--step` key (`attended` or
  `unattended` in its `writes`) and the command carries `--yes`, which a caller passes only after the person said yes in
  this session. `--yes` without `--attended` is refused, so no config turns on an unattended
  production write.
- **Unattended writes.** Off. A write command treats a call without `--attended` (passed only when
  a person is present in this session) as unattended, and writes then only where committed config
  marks that write's `--step` key `unattended` for that environment or external system.
