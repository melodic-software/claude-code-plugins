# Expose a live prototype through its own quick tunnel

Guests in a shared interview can click through a running prototype whose scripts a model wrote.
The interview page keeps owner and guest credentials in its origin's browser storage, so those
scripts must never run in that origin. Each prototype the owner approves gets its own quick tunnel.
`trycloudflare.com` is on the [Public Suffix List](https://publicsuffix.org/list/public_suffix_list.dat),
so every quick tunnel host is a separate site. By default the tunnel serves a copy of a static
build.

## Considered options

- **A path on the session's tunnel.** The scripts would share the origin that holds the
  credentials, and the guest listener would need a forwarding route.
- **A hostname on the owner's named tunnel for each prototype.** It would be the same site as an
  interview on that domain, and adding a route needs a Cloudflare API credential during the session.
- **One gateway tunnel for all prototypes.** The prototypes would share an origin with each other.
- **Tunnel a local dev server by default.** That publishes the dev server's whole file-serving
  surface. [A Vite advisory](https://osv.dev/vulnerability/GHSA-4r4m-qw57-chr8) describes arbitrary
  files leaking from a dev server exposed to a network. A port is allowed only when the owner
  attests that it runs on sample data.

## Consequences

- A port may never be a session's control listener. This extends the
  [guest listener boundary](0077-expose-only-a-guest-listener-through-the-shared-interview-tunnel.md)
  to every session on the machine.
- The content policy cannot stop a page from navigating elsewhere with what a guest typed. Sample
  data is the control for that.
- The port is watched once a second, so a server swapped between two checks is not caught.
