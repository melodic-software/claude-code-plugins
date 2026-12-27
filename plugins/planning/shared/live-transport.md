# Live transport

A live prototype never rides the session tunnel, a hostname on the owner's named tunnel, or one
shared gateway tunnel: model-written prototype scripts must never share an origin or site with the
interview page (which holds owner and guest credentials in browser storage) or with other
prototypes. On Approve the server's live starter (`QuickTunnelStarter`) gives each prototype its
own quick tunnel on `trycloudflare.com`, which is on the
[Public Suffix List](https://publicsuffix.org/list/public_suffix_list.dat) so every quick tunnel
host is a separate site and never reaches the interview page's storage (and needs no Cloudflare API
credential during the session). Its url must be such a host (`session.LIVE_URL`). By default it
serves a copy of a static build rather than tunneling a local dev server, because exposing a dev
server publishes its file-serving surface (for example,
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
  own ports and on a port that answers the session-bridge ping as a control listener does. Checked
  again on every start and restart, and once nothing listens on the port the entry ends (`failed`).
  Because the port is polled once a second, a server swapped onto that port between checks is not
  caught and stays exposed through the tunnel; press Stop before reusing a tunneled port. Only the
  tunnel is the plugin's: Stop, `share.sh stop` and `live-stop` never stop that server, and
  `share.sh` says it keeps running.
- **Records.** `<data_dir>/.shared-live/<id>.json` (0600, the folder 0700): the tunnel's pid, url,
  port, marker and process start, as the session record holds them, plus `server` for the static
  server; on an end, `endedAt` and `reason`. The session tunnel's `.shared-tunnel.json` is unchanged.
- **Watch.** Once a second, apart from the session tunnel's watch: an exited tunnel is restarted to
  the same port, an exited static server is restarted on the same copy behind a new tunnel. The new
  url replaces the old on the running entry with no new Approve. A record ended as `stopped` from
  outside the server (`share.sh`) is never restarted; its entry ends. After 5 failed restarts in a row
  (2 s backoff, doubling to 32 s), the entry ends with reason `failed`.
- **Ends.** Stop, live off, end session, `share.sh stop` and `share.sh live-stop <id>` each stop
  both processes. A server restart keeps a running live prototype and takes it back. The server's
  start ends an entry whose processes are gone and puts a `starting` one back to pending.
  `ensure-running` (with the server down) and the server's shutdown sweep the records: one whose
  processes are gone, or every one once the session ended, ends.
