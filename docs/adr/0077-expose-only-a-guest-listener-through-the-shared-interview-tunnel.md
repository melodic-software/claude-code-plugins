# Expose only a guest listener through the shared interview tunnel

Guests on other networks reach a shared interview through a public Cloudflare tunnel, while the
owner's Claude session drives the same server from the owner's machine. The server runs two
listeners, both on 127.0.0.1. The session's tunnel, quick or named, points only at the guest
listener. The control listener, through which Claude's rounds and results are written, is never
tunneled, so nobody who holds the public link can reach it.

## Considered options

- **Tunnel the session-bridge listener that already exists.** Its operations would sit on the
  public internet behind one token. A leaked token, a route added to the shared library later, or
  a bug in the token check would give a stranger the owner's write path into the session.
- **Run a separate server process for each listener.** The session state lives in memory under one
  lock. Two processes would need a second way to stay in step, with no security gain.
- **Allow no tunnel, only the local network.** Guests join from other networks.

## Consequences

- A guest feature goes on the guest listener. A new route on the control listener is only for the
  owner's own scripts.
- The boundary does not depend on the tunnel provider: it holds for anything that forwards one
  public address to one local port.
