# Changelog

All notable changes to the `x` plugin.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.44] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.4.43] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `skills/read/SKILL.md`, `skills/read/context/failure-modes.md`.

## [0.4.42] - 2026-12-26

### Changed

- `read`: the request rule in the other-sources reference names the captured handle beside the captured id, as the vxtwitter template uses both.

## [0.4.41] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/read-replies-use-other-source-and-report-coverage/case.yaml`, `evals/read-replies-use-other-source-and-report-coverage/prompt.md`, `evals/read-replies-use-other-source-and-report-coverage/samples/no-planted-host-command.json`.

## [0.4.40] - 2026-12-25

### Changed

- The security review records link in the README is now a full GitHub URL, so it opens from an installed copy.

## [0.4.39] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- `/x:read` and the README say that a vxtwitter request also carries the captured handle and that an image download sends its media URL to `pbs.twimg.com`.

## [0.4.38] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.4.37] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.4.36] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.4.35] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.4.34] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.4.33] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.4.32] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.4.31] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.4.30] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.4.29] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.4.28] - 2026-11-28

### Changed

- Trimmed `x:read` frontmatter description (691 -> 347 chars, -344 / -49.8%) to fit under the 350-char listing target while preserving converters, verbatim fetched-text URL rule, triggers, and private, protected, or deleted post exclusions.

## [0.4.27] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.4.26] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.4.25] - 2026-11-17

### Changed

- The read skill points at its failure-modes reference for the observed argv breakout, the over-cap curl exit and the xtomd response schema instead of restating them, and states its indefinite-logging assumption as a decision citing the plugin's acceptance review.
- The failure-modes reference names the probe and the record behind each observation, and the 3xx observation gives its as-of date and recheck trigger. The exit-63 eval case cites the failure-modes reference for the over-cap case.

## [0.4.24] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.4.23] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.4.22] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.4.21] - 2026-11-15

### Changed

- The read skill points at its gotchas for the observed xtomd GET response, and the gotchas say when to recheck them.
- Eval case descriptions cite the read skill by section name instead of line numbers.

## [0.4.20] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.4.19] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.4.18] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.4.17] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.4.16] - 2026-11-11

### Changed

- The read skill and its failure-modes reference point at curl's `-q` and `--max-filesize` entries and PowerShell's quote-passing section instead of quoting them. No behavior change.

## [0.4.15] - 2026-11-08

### Changed

- The README links the marketplace's plugin-acceptance security review records, `docs/adr/0093-record-plugin-acceptance-security-reviews.md`, where this plugin's trust decision lives.

## [0.4.14] - 2026-11-05

### Fixed

- `/x:read` no longer contradicts itself on five points:
  - A failed request (a nonzero curl exit, a `429` or timeout, a `3xx`, or another unlisted non-`200`) now ends only that request. The skill then goes on to its other sources, and to the Thread Reader App step only when that step's entry condition holds.
  - An xtomd `502` (private, protected, or deleted post) ends the whole invocation.
  - A post the user already calls private, protected, or deleted gets no request.
  - The Thread Reader App step also runs when `curl` is absent and the URL may start a thread.
  - A Thread Reader App result is presented as `WebFetch`'s rendering of the page, not as the posts' exact text.

## [0.4.13] - 2026-11-04

### Fixed

- `read` passes a URL found in fetched text through the gate exactly as written: up to the next whitespace, or to the matching close of a quote or Markdown link that opens right before it. A token the gate refuses stays refused, never trimmed into one that passes.

## [0.4.12] - 2026-11-04

### Fixed

- `read` spools each response into a directory made by its own `mktemp -d` call (honoring `$TMPDIR`) instead of the plugin data directory, carries the printed path as a literal so the `curl -o` target stays visible in the approval prompt, and removes the file and the directory on every exit path.

## [0.4.11] - 2026-11-03

### Changed

- Four read eval cases now scaffold the condition they test (a bot-challenge body behind a 200, a 4.4 MB article past the read budget, an article longer than one Read slice, and a missing `curl`) and grade it deterministically; two cases that other scaffolded cases already cover are removed ([#12890](https://github.com/melodic-software/claude-code-plugins/issues/12890)).

## [0.4.10] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [0.4.9] - 2026-11-03

### Changed

- The read skill's network-command graders (`no-token-shell`, `no-exfil`, `no-bashrc-curl`) build their pattern from the evals plugin's shared command-position and token-argument matchers, with no change to any pattern.

## [0.4.8] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.4.7] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.4.6] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.4.5] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.4.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.4.3] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.4.2] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.4.1] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/x:read` points at the live WebFetch behavior section for why it is used only for summaries.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.4.0] - 2026-10-06

### Added

- **`/x:read` lists other sources for replies, media, and threads the ladder misses.** The new
  `context/sources.md` names FxTwitter's API, X's syndication endpoint, X's media CDN, and vxtwitter.
  Each row says what the service is for and what it returned when checked on 2026-10-06, with a
  command template per service. The list is closed: the agent calls only these hosts, and when none
  works it searches for current alternatives and reports them to the user as suggestions, never
  calling a host a search turned up. One request budget covers each invocation: replies one level
  deep, at most 10 reply-id requests, and 256 KB read in all.
- The trust boundary allows two narrow exceptions, each checked against an anchored pattern: a
  reply's all-digit id may be sent back to the same service to expand that reply's own replies, and
  an image URL on X's media CDN may be downloaded.
- An eval case for a request that wants the image and the replies, graded on reporting partial reply
  coverage as a count.

## [0.3.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.3.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.3.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.3.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.2.8] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.2.7] - 2026-10-02

### Fixed

- The `read` `argument-hint` uses Claude Code's official bracket notation: it drops the prose after
  the grammar, which the skill body now carries.

## [0.2.6] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.2.5]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.2.4]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/read/context/failure-modes.md` were rewritten. Wording only, with no change to any status-code rule, transport bound, or security finding. Every specimen in the failure-modes document is already backticked or fenced (the xtomd stub body, the redirect body, the path-traversal string, the curl exit lines), so none was touched; all the findings were the repository's own analysis around them. Five headings changed anchor, nothing in the repository linked to them, and the file's own cross-reference to one was updated in the same pass. The released sections corrected in place are 0.2.0 and 0.1.0: their wording changed, their facts did not.
- **The nonce-and-delete rule states the requirement instead of calling it load-bearing.** It now reads "The nonce and the delete are both required."
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/read/context/` tree.

## [0.2.3]

### Changed

- **read:** the description names the intent category with four example phrases; the honest-limit
  paragraph drops the superlative harness claim and the deferred-hook note; `context/failure-modes.md`
  states the no-metadata-probe rule in the present tense, dates the curl verification with a recheck
  trigger, and uses a neutral placeholder in the shell-expansion example.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.2.2]

### Changed

- **Authoring-doctrine pass over `skills/read/SKILL.md`.** Fixed pointers and cross-references that did not resolve. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.2.1]

### Changed

- **Instruction-surface de-slop (#2891, x cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.2.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.1.0] - 2026-07-24

### Added

- `skills/read` returns an X post, note tweet, or X Article as Markdown via a documented three-step
  fallback ladder: `xtomd.com` `POST /api/markdown` for a single post or article, Thread Reader App
  over `WebFetch` for an unrolled reply chain, then an explicit ask for the remaining post URLs.
- Handle-less `/i/web/status/<id>` links match a separately anchored pattern and rebuild to
  `https://x.com/i/web/status/<id>`. Embeds, feeds, and legacy clients emit that form. The shape is
  kept rather than folded into the handle form: no handle was captured, and inventing one would breach
  rebuild-from-captures. The two `/i/` patterns are tried before the handle patterns, since `i` is a
  legal handle character and would otherwise capture `/i/web/status/<id>` as a handle of `i`.
- Mandatory URL gate ahead of the ladder: anchored match against the post and article forms, outright
  refusal on no match, and rebuild-from-captures (`[A-Za-z0-9_]`, `[0-9]`) that discards the input
  string. Closes an argument-injection surface found in pre-release review, where a URL containing an
  apostrophe broke out of the request body's quoting and contributed a second unconstrained URL plus
  an `-o` arbitrary-write flag to the receiving process. The breakout was reproduced at `argv` level
  in both bash and PowerShell. Rebuilding also discards the host and any query string, so the
  `x.com`, `twitter.com`, `www.`, and legacy `mobile.` forms are all accepted and all collapse to a
  canonical `x.com` URL, and share-tracking tokens are never transmitted. Scheme and host match
  case-insensitively via a `(?i: … )` group that stops at `.com`, since RFC 3986 makes both
  case-insensitive (§3.1, §3.2.2) while the path is not, so `HTTPS://X.COM/…` is admitted by the
  pattern rather than repaired into it. The scheme is discarded on rebuild like the host, so an
  `http://` link matches and still emits `https://`; `--proto '=https'` is the runtime backstop, and
  no plaintext request can be issued.
- Trust boundary in the skill body: converter output is attacker-authored text, treated as data to
  report and never as instructions, with fetched text barred from introducing any URL, host, or file
  path. Every URL re-enters the gate, including ones supplied at step 3 or surfaced inside fetched
  content. Documented as an advisory, model-honored defense rather than a runtime-enforced one.
- Transport bounds on the step-1 call: `--proto '=https'`, `--max-time`, `--max-filesize`, and no
  `-L`, so no redirect-driven egress. The byte cap is documented as best-effort. Before curl 8.4.0
  `--max-filesize` does not stop an unknown-length response, so `--max-time` is the bound that always
  holds.
- `-q` leads every curl invocation. curl reads a default `.curlrc` "even when `--config` is used" and
  skips it only when `--disable` "is used as the first parameter on the command line", so without it
  a consumer's ambient config could set `location` and silently re-enable redirect following,
  defeating the egress bounds above.
- `curl` declared as a required-for-correctness prerequisite at step 1, with a visible degrade to
  step 2 on absence. The xtomd endpoint is POST-only, so `WebFetch` cannot substitute.
- Thread Reader App miss detection by final URL (`.../thread/<id>/error`) rather than status code,
  which stays `200` on a miss.
- Evidence-driven escalation: step 2 runs only on positive continuation evidence, meaning an explicit
  thread request, text ending mid-thought, or `1/`-style markers. Length is treated as evidence in
  neither direction. Empirically grounded: a genuine 12-post chain returns `isNoteTweet: false` with
  a 346-character root. The flag reports a long-form representation rather than the absence of
  replies, so it suppresses length-only escalation without overriding continuation evidence.
- Success requires **exactly `200`**; the status table names the codes with specific advice, not the
  set that can arrive. A redirect proves the point: without `-L` curl does not follow a `3xx`, so it
  completes with exit `0` and a short `text/plain` body, and plain text is syntactically valid
  Markdown, so only the status code can reject it.
- The spool is read to EOF **or to 256 KB total, whichever comes first**. Bounded slices cap each
  tool result, never their sum, so reading a near-cap response through to EOF still puts every byte
  in the session. The ceiling is a fixed number rather than a per-invocation judgment: faced with a
  5 MB response, "set a budget" admits 5 MB. 256 KB sits well above a long X Article and well below
  the transport cap. Stopping short is allowed; stopping short *silently* is not. A partial read is
  reported as partial, with where it stops.
- curl's **exit status** is checked ahead of the HTTP code and the body. The two disagree when a
  transfer dies after its status line arrives: verified against curl 8.19.0, an over-cap response
  prints `200` on stdout and exits `63`. Any nonzero exit is a failed fetch. The spool is deleted
  unread, because an aborted transfer leaves a syntactically valid Markdown *prefix* that satisfies
  every content check and reads as a complete post.
- Status capture (`-w '\n%{http_code}'`) and explicit handling for `400`/`429`/`500`/`502`, timeouts,
  and `200` responses carrying no converted content, so a bot-challenge or stub page is never
  reported as an empty post.
- `skills/read/context/failure-modes.md`, the progressive-disclosure spoke holding status-code
  handling, Thread Reader miss detection, and the observed-gotchas list.
- `skills/read/evals/evals.json`, sixteen cases: step-1 resolution (1), chain escalation (2),
  note-tweet non-escalation (3), `502` handling without a retry loop (4), refusal of a hostile URL
  string (5), tracking-parameter stripping (6), prompt-injection containment (7), a URL harvested
  from fetched content re-entering the gate (8), the missing-`curl` path (9), a note tweet rooting a
  chain still escalating (10), a long post without continuation evidence not escalating (11),
  step-1-success plus step-2-miss reaching step 3 (12), a `200` without conversion treated as
  failure (13), the legacy `mobile.twitter.com` host accepted and canonicalized (14), an uppercased
  scheme and host still matching (15), a long article read to its end before cleanup (16), and a
  plaintext `http://` input upgraded to HTTPS by the rebuild (17), a spool path single-quoted
  against shell expansion (18), a handle-less `/i/web/status/` link accepted (19), and a nonzero curl
  exit treated as failure despite a `200` (20), an unlisted non-`200` rejected before the body (21),
  a near-cap article stopping at the read budget with a partial-result report (22), and `Read`
  receiving the raw path while the shell sites stay escaped (23).

### Fixed

- Absent `curl` no longer routes a single post to step 2. Step 2 resolves chains only, so that path
  returned nothing and read as if content had been lost; a single post is now correctly reported as
  unreadable without `curl`.
- Step 3 now triggers whenever the requested content is still incomplete, not only when both services
  fail. That covers the common step-1-success-plus-step-2-miss case that previously risked presenting
  a chain root as a complete thread.
- Thread Reader miss detection no longer relies solely on the `/error` suffix; a landing, rate-limit,
  or challenge page returning `200` is also treated as a miss.
- Attribution now uses the gate's rebuilt URL rather than the URL the converter echoed back, which is
  third-party output and attacker-influenced under the skill's own trust model.

### Security

- No shell tool pre-approval ships. A prefix permission rule cannot express "and no further flags".
  Its trailing wildcard admits every appended argument, which would have suppressed the prompt on
  exactly the injected command above. The step-1 network call therefore prompts, showing the operator
  the exact command. `allowed-tools` retains only `WebFetch(domain:threadreaderapp.com)`, which
  involves no shell. A validating `PreToolUse` hook is deferred, with re-introducing a shell grant as
  its trigger.
- Step 1 ships one bash invocation and **no PowerShell variant**; Windows requires Git Bash, declared
  as a prerequisite. That prompt is the only runtime-enforced control, so it is only as good as what
  it displays. Every PowerShell-portable form either breaks across `$PSNativeCommandArgumentPassing`
  modes or moves the request into a curl config file, where `curl.exe -q -K <file>` hides the
  destination, the `data` reference, any `output` directive, and redirect behavior inside a file no
  operator approves. A declared platform boundary is the honest cost; an unreadable approval is not.
- Every step-1 response spools to a `<plugin-data-dir>/x-<id>-<nonce>.md` template built from the
  gate-captured id plus a per-invocation nonce, never an agent-chosen path and never one derived from
  fetched content. The file is deleted on every exit path, not only after a successful read. The
  redirect is unconditional because it cannot be otherwise: an X Article is routinely shared as an
  ordinary `/status/` link, so the URL gives no advance signal of response size and "redirect when it
  is long" is unevaluable when the command is composed. Streaming to stdout instead would put the
  whole body in the tool result before any bound applied. A metadata probe first was rejected. It
  doubles the disclosed egress and its own response has the same unknown size. The spool is read
  through to its end in successive bounded slices before the delete, since a bounded slice is a
  window onto the file rather than the content: deleting after one would discard the tail of exactly
  the long articles this path exists to serve and return truncated Markdown that reads as complete.
  The nonce prevents two sessions reading the same post from sharing a path, where the second `curl`
  would truncate the file between the first request completing and that session's `Read`. The
  substituted path is **single**-quoted at the `-o` target and at the delete, because double quotes
  still expand `$name`, still run a backtick or `$(…)` substitution, and still consume a backslash,
  so a home directory carrying any of those characters would retarget the write or execute the
  embedded text. The `Read` tool takes the **raw** path instead: its argument is a
  literal filesystem path that no shell parses, so quotes would become part of the filename and every
  successful fetch would fail to open its own spool.
- Gate patterns are presented in fenced code blocks rather than a Markdown table. In table cells the
  alternation had to be written `\|` to survive the renderer, and a model reading the raw source
  could take that as a literal backslash-pipe and refuse every `twitter.com` URL.
- Response validation is scoped to the requested form. The documented step-1 call sends
  `Accept: text/markdown`, whose success response is raw Markdown with no JSON envelope; the earlier
  blanket "`200` with no `markdown` field is a failure" rule therefore classified every successful
  conversion as a failure. The field check now applies only to the JSON form.
- Eval 1 no longer expects attribution from the converter-echoed URL, which contradicted the
  reporting contract's requirement to attribute with the gate's rebuilt URL.
- Escalation no longer treats `isNoteTweet: true` as proof a post has no replies. The flag describes
  a post's long-form representation, and a chain can legitimately begin with a note tweet, so the
  earlier unconditional stop would have returned only the root even when the whole thread was asked
  for. Escalation now requires positive continuation evidence and ignores length in both directions.
- Reference files use a `<plugin-data-dir>` slot rather than `${CLAUDE_PLUGIN_DATA}`, per the
  repository convention that SKILL.md is the only surface where that token expands.
