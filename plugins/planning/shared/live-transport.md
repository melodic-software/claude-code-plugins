# Live transport

The interview holds owner and guest credentials in browser storage. Keep prototype scripts on
a separate site and tunnel. On approval each prototype normally gets a fresh Quick Tunnel on
`trycloudflare.com`, a [public suffix](https://publicsuffix.org/list/public_suffix_list.dat).
This gives each prototype its own site without a Cloudflare API credential. For a stable address,
[configure a dedicated sandbox](#dedicated-sandbox).

The default target is a static build copy. Exposing a dev server publishes its file-serving surface (for example,
[Vite advisory GHSA-4r4m-qw57-chr8](https://osv.dev/vulnerability/GHSA-4r4m-qw57-chr8) for
arbitrary file reads); a local port is allowed only when the owner attests that it runs on sample
data.

- **Folder (the default).** `add-live` refuses a build folder holding a link, a junction, a hidden
  name, a hard link or a special file, or more than 2000 files or 50 MB. Approve copies it again, with the same
  walk, into `<data_dir>/live/<id>/`, and `liveserve.py` serves only that copy on 127.0.0.1: GET and
  HEAD (405 otherwise), no folder listing, no dotfile, a path that resolves outside the copy 404, and
  every answer with `Content-Security-Policy: default-src 'self'; connect-src 'self'; form-action
  'self'; frame-ancestors 'none'; base-uri 'none'`, `Referrer-Policy: no-referrer`, `nosniff` and
  `Cross-Origin-Opener-Policy: same-origin`. CSP cannot stop the page navigating itself elsewhere, so
  a prototype holds sample data only. A request with a body gets its answer and a closed connection;
  at most 16 files are sent at once (503 past a 10 s wait). A change to `staging/` after Approve is
  not served.
- **Port.** Needs the owner's attestation. Refused (400 `bad-field`, field `port`) on the session's
  own ports and on a port that answers the session-bridge ping as a control listener does. Every
  restart, resume and watch poll checks again. A disallowed port or a poll that finds no listener
  ends the entry (`failed`). A replacement can receive traffic between polls, and other servers
  can look like the original. Press Stop before reusing a tunneled port. Only the
  tunnel is the plugin's: Stop, `share.sh stop` and `live-stop` never stop that server, and
  `share.sh` says it keeps running.
- **Records.** `<data_dir>/.shared-live/<id>.json` (0600, the folder 0700): the tunnel's pid, url,
  port, marker and process start, as the session record holds them, plus `server` for the static
  server; on an end, `endedAt` and `reason`. The session tunnel's `.shared-tunnel.json` is unchanged.
- **Watch.** Once a second, apart from the session tunnel's watch: an exited tunnel is restarted to
  the same port, an exited static server is restarted on the same copy behind a new tunnel. A
  Quick Tunnel gets a new URL. A named tunnel keeps its URL and the configured API token lets
  the server update ingress to the new port. A record ended as `stopped` from
  outside the server (`share.sh`) is never restarted; its entry ends. After 5 failed restarts in a row
  (2 s backoff, doubling to 32 s), the entry ends with reason `failed`.
- **Ends.** Stop, live off, end session, `share.sh stop` and `share.sh live-stop <id>` each stop
  both processes. A server restart keeps a running live prototype and takes it back. The server's
  start ends an entry whose processes are gone and puts a `starting` one back to pending.
  `ensure-running` (with the server down) and the server's shutdown sweep the records: one whose
  processes are gone, or every one once the session ended, ends.

## Dedicated sandbox

For a stable link or a prototype that uses [Server-Sent Events (SSE)](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/#limitations),
create a **separate named Cloudflare tunnel** and point a dedicated hostname at it using the
[named tunnel setup](README.md#a-stable-guest-link-the-named-tunnel). Use a different registrable domain.
For example, `proto.sandbox-example.net` can accompany `interview.example.com`, while
`proto.example.com` shares the interview's site and is refused. Keep the requested interview
site separate even if the interview falls back to a Quick Tunnel. Browsers may still hold
credentials for the requested address. When both tunnels are named,
the server also compares their account and tunnel IDs. Copying a token to a second file still
identifies the same tunnel.

`live_sandbox.py` rejects matching hosts, parent or child domains and names sharing a registrable
domain. It uses a curated set of multi-label suffixes such as `co.uk` and `pages.dev` and
compares the last two labels elsewhere.

Set these operator-only options in userConfig or pass the corresponding flags to `ensure-running`.
Keep token files private (mode `0600` on Unix) and use absolute paths or paths starting with `~/`.

| Option | Flag | Purpose |
|---|---|---|
| `live_sandbox_hostname` | `--live-sandbox-hostname` | Dedicated hostname without a scheme, port or path |
| `live_sandbox_token_file` | `--live-sandbox-token-file` | Run token file for that tunnel |
| `live_sandbox_api_token_file` | `--live-sandbox-api-token-file` | Optional connector API token file with the same permissions as `tunnel_api_token_file` |

With the API file the server checks connectors, routes the hostname to `http://127.0.0.1:<port>`
before starting cloudflared and verifies the route afterward. Build folders require
`live_sandbox_api_token_file` because the static server chooses an ephemeral port on each launch.
For manual ingress, use a port target and point the sandbox hostname at `http://127.0.0.1:<port>`
with the exact port the owner attests to. The interview's default port `8765` does not apply.
The server checks that the hostname is free before starting cloudflared.

Omit `--live-sandbox-hostname` to keep the saved configuration. Pass `--live-sandbox-hostname ''`
to clear it and return to Quick Tunnels. If a sandbox token file is unusable, `ensure-running`
warns and keeps the settings so the interview can continue. Fix the file before choosing Approve.
Approval refuses an invalid sandbox or a failed route without switching to a Quick Tunnel.
One prototype at a time can use the hostname (`409 live-busy`). Stop it before approving another.

Successive prototypes at that address share browser storage and may inherit
service workers. Use a fresh Quick Tunnel when prototypes need isolation from each other.
When rotating tokens, replace the files in place. The watch retries unreadable tokens for a
limited number of consecutive checks. Clearing the sandbox, changing its hostname or run token
path, or breaking site or tunnel isolation ends the old connector at the next check.
Existing Quick Tunnels keep using Quick Tunnels when they restart.
