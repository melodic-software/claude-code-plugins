# session-bridge

Carries a local page's events to a live Claude Code session for the planning interview, shared
interview (`plugins/planning/shared/`), notes bridge (`lib/ui-feedback/notes_bridge.py`), and
interactive views (`view_bridge.py`). See [`session_bridge.py`](session_bridge.py),
[`view_bridge.py`](view_bridge.py), [`watch.sh`](watch.sh), and [`wake.sh`](wake.sh) for port hooks,
routes, exit codes, and CLI subcommands.

## Files

Edit sources in this directory. [`scripts/plugin-bundles.d/lib-shell.txt`](../../scripts/plugin-bundles.d/lib-shell.txt)
maps copies into plugins and [`scripts/plugin-bundle-parts.txt`](../../scripts/plugin-bundle-parts.txt)
keeps `loopback_http.py` beside `session_bridge.py`. Assemble a plugin locally with
`bash scripts/assemble-plugins.sh --plugin <name>`. Keep `watch.sh`, `wake.sh`,
`session-bridge.conf`, and the app's control script in the same folder because the shell scripts
resolve each other beside themselves.

## The loopback adapter

Security and platform rationale for [`session_bridge.py`](session_bridge.py) and
[`watch.sh`](watch.sh):

- **Loopback, `Host`/`Origin`, and token guard:** binds `127.0.0.1` only, requires a matching `Host`
  (`127.0.0.1:<port>` or `localhost:<port>`) and matching `Origin` when sent, and requires the
  per-run `X-<Name>-Token` header on every `POST` and on `/api/wait` (unless the app sets a separate
  `watch_token` gating `/api/wait` and lease release).
- **Header via stdin:** `watch.sh` passes the auth header to `curl` via `-H @-` so the token never
  appears in process argv (readable by other local users on Linux without `hidepid` and on macOS).
- **Exclusive bind on Windows:** binds with `SO_EXCLUSIVEADDRUSE` without address reuse so another
  local process cannot hijack the port and intercept requests carrying the token.
- **No parent-pid liveness check:** on Windows, Claude Code's Bash shell has parent pid 1, so
  `watch.sh` instead exits after `WAIT_EMPTY` empty waits so orphaned watchers terminate and the
  idle server expires.
- **Line-separator escaping:** `dumps_line` escapes U+2028 and U+2029 so JSONL readers never split a
  line on them.

## Delivery as data

Every `/api/wait` response prepends `DATA_NOTE` (`session_bridge.py`), framing all page fields and
reader text as untrusted data rather than a user turn. Because `watch.sh` emits the body as
background-task tool output and the bridge executes no actions itself, any action requested from a
page still passes normal confirmation and permission gates.

## The view app

[`view_bridge.py`](view_bridge.py) serves interactive pages built by `lib/view-builder.mjs --connect`
with `connect-src <origin>` (rendered-views rule 3).

**Threat model:** `GET /api/token` requires `Sec-Fetch-Site: same-origin` plus matching `Host` and
`Origin` so the page token never enters saved or published HTML markup and cross-origin browser
pages cannot read it. Because non-browser local clients (such as `curl`) can send those headers, the
bridge assumes a single-user workstation; another OS user on the same machine can reach the loopback
port. The page token opens `POST /api/action` only, while `/api/wait` and lease release require the
separate watcher token in the `0600` session env file, never served by `/api/token`.

### Rendered-views rule 9

| Rule 9 bullet | How it holds |
|---|---|
| The page sends only reader input and builder ids | `view-runtime.js` sends picked row ids, option keys, and textarea text; `view_bridge.py` rejects anything else |
| Page fields reach the session as data, never as the user's message | `DATA_NOTE` on every wait response, delivered as background-task output ([Delivery as data](#delivery-as-data)) |
| An unguessable per-session token authenticates every message | Per-run `secrets.token_urlsafe(32)` page token and separate watcher token (`0600` env file); server stops on idle timeout so tokens expire with the session |
| No message triggers a gated action without its gate | Bridge and view app store and deliver only; nothing executes actions |

## The channels adapter

No app ships `session_bridge.py relay` yet; the planning interview remains on the loopback watcher.
Channel relay events name only `data_dir`, `seq`, and `count` (never page text), so untrusted page
content never enters a channel notification.

Upstream pointers for `select_transport` (`session_bridge.py`):

- **Channels status and server contract:**
  [channels research preview](https://code.claude.com/docs/en/channels#research-preview),
  [server options](https://code.claude.com/docs/en/channels-reference#server-options),
  [notification format](https://code.claude.com/docs/en/channels-reference#notification-format).
- **Managed-source precedence (`managedSourcesBehavior: "merge"` unsupported; HKCU ignored; HKLM on
  WSL requires `wslInheritsWindowsSettings`; cloud sessions skip MDM):**
  [managed-settings](https://code.claude.com/docs/en/managed-settings#how-claude-code-combines-managed-sources)
  (as of 2026-10-18; recheck when source ranking, storage locations, or file-tier merge rules
  change).
- **Auth, providers, and enterprise policy:**
  [channels](https://code.claude.com/docs/en/channels) (opening note; `_MANTLE` and `_ANTHROPIC_AWS`
  provider checks are ours),
  [authentication precedence](https://code.claude.com/docs/en/authentication#authentication-precedence)
  (as of 2026-10-30),
  [enterprise controls](https://code.claude.com/docs/en/channels#enterprise-controls),
  [enable channels for your organization](https://code.claude.com/docs/en/channels#enable-channels-for-your-organization),
  and [restrict which channel plugins can run](https://code.claude.com/docs/en/channels#restrict-which-channel-plugins-can-run)
  (as of 2026-10-11; recheck when auth/provider lists, plan defaults, policy keys, or startup
  notices change).
