# Browser sessions

Named sessions isolate cookies, storage, cache, history, and tabs. Use `-s=<name>` on every command in a flow.

## Contents

- [Named session flow](#named-session-flow)
- [Session lifecycle](#session-lifecycle)
- [Implicit session via env](#implicit-session-via-env)
- [Persistent profiles](#persistent-profiles)
- [Attach to a running browser (CDP)](#attach-to-a-running-browser-cdp)
- [Attach to the user's browser (extension)](#attach-to-the-users-browser-extension)
- [Patterns](#patterns)
- [Naming discipline](#naming-discipline)

## Named session flow

```bash
playwright-cli -s=auth    open https://app.example.com/login
playwright-cli -s=public  open https://example.com      # separate browser, separate state
playwright-cli -s=auth    fill e1 "user@example.com"
playwright-cli -s=public  snapshot
```

Each `-s=<name>` is its own daemon-managed browser. Default (unnamed) session is fine for one-off commands but hard to isolate in multi-step flows, so use names.

## Session lifecycle

```bash
playwright-cli list                   # show active sessions
playwright-cli list --all             # include attachable browsers and profiles
playwright-cli -s=<name> close        # stop one
playwright-cli close-all              # stop all sessions (scope: below)
playwright-cli kill-all               # force-kill zombie daemons; also the recovery for socket errors
playwright-cli -s=<name> delete-data  # remove persistent profile data
```

`close-all` and `kill-all` reach past your own sessions (each one's scope: upstream's [Sessions](https://github.com/microsoft/playwright-cli#sessions)). When other agents may be driving browsers at the same time, close your own session by name and keep `kill-all` for recovering from a stuck daemon.

**Always `close` when done.** Zombie browsers consume RAM and hold file locks on persistent profile directory.

If a headless session reports the browser is not open after a pause, run `open` again and redo any in-memory setup. Before a long pause mid-flow, raise the idle limit with `open --idle-timeout=<ms>`.

- **Pointer**: when you need the idle-shutdown default or which sessions it applies to, run `playwright-cli open --help` live, or fetch upstream's [session-management reference, "Browser Session Commands"](https://github.com/microsoft/playwright-cli/blob/main/skills/playwright-cli/references/session-management.md#browser-session-commands); correlate with the [v0.1.20 release notes](https://github.com/microsoft/playwright-cli/releases/tag/v0.1.20).

## Implicit session via env

```bash
export PLAYWRIGHT_CLI_SESSION=todo-app
playwright-cli open https://example.com   # implicit -s=todo-app
```

Useful when an outer script pins session name and inner commands shouldn't repeat it.

## Persistent profiles

Use `--persistent` to save the profile to disk (cookies + storage carry across browser restarts):

```bash
playwright-cli -s=auth open https://app.example.com --persistent
playwright-cli -s=auth close
# ... later ...
playwright-cli -s=auth open https://app.example.com    # still logged in
```

- **Pointer**: for what a session keeps without `--persistent`, read upstream's [storage-state reference, "Security Notes"](https://github.com/microsoft/playwright-cli/blob/main/skills/playwright-cli/references/storage-state.md#security-notes).

For explicit profile location:

```bash
playwright-cli -s=auth open <url> --profile=/path/to/profile
```

A profile directory admits one running browser at a time, so a second session on it fails. For a login several agents need at once, use the [shared login state](storage-and-auth.md#shared-login-state) instead.

## Attach to a running browser (CDP)

For debugging against an already-open Chrome/Edge:

```bash
# List attachable browsers and profiles first
playwright-cli list --all

# By remote debugging channel (browser must have remote debugging enabled:
# chrome://inspect -> "Allow remote debugging for this browser instance")
playwright-cli attach --cdp=remote-debugging://chrome
playwright-cli attach --cdp=remote-debugging://msedge

# Specific browser profile via Playwright Extension
playwright-cli attach --cdp="extension://chrome/Profile 1"

# By explicit CDP endpoint
playwright-cli attach --cdp=http://localhost:9222
```

Supported channels: `chrome`, `chrome-beta`, `chrome-dev`, `chrome-canary`, `msedge`, `msedge-beta`, `msedge-dev`, `msedge-canary`.

## Attach to the user's browser (extension)

To work in the user's own browser profile (their tabs and logins), attach through the Playwright Extension. Name the browser, and name the session for the task:

```bash
playwright-cli attach --extension=chrome --session=checkout-review
playwright-cli -s=checkout-review goto https://app.example.com
playwright-cli -s=checkout-review detach
```

Preserve the user's tabs: end the session with plain `detach`, and close its tabs only when the user says they no longer need them.

- **Pointer**: before any cleanup of the session, and for the browser choice, the tab-group flags and the error when the extension is missing, fetch upstream's [session-management reference, "Attach via browser extension"](https://github.com/microsoft/playwright-cli/blob/main/skills/playwright-cli/references/session-management.md#attach-via-browser-extension) live; correlate with the [v0.1.25 release notes](https://github.com/microsoft/playwright-cli/releases/tag/v0.1.25).

## Patterns

**Concurrent scraping**: open N browsers in parallel, wait on each pid (a bare `wait` returns 0
even when an open failed), then collect:

```bash
pids=() rc=0
for site in site1 site2 site3; do
  playwright-cli -s="$site" open "https://$site.com" &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || rc=1; done
[[ $rc -eq 0 ]] || echo "a session failed to open" >&2
playwright-cli -s=site1 snapshot
playwright-cli -s=site2 snapshot
playwright-cli -s=site3 snapshot
playwright-cli -s=site1 close
playwright-cli -s=site2 close
playwright-cli -s=site3 close
```

**A/B comparison**: two sessions, identical flow, diff screenshots:

```bash
playwright-cli -s=variant-a open "https://app.com?variant=a"
playwright-cli -s=variant-b open "https://app.com?variant=b"
playwright-cli -s=variant-a screenshot --filename=<artifacts>/variant-a.png
playwright-cli -s=variant-b screenshot --filename=<artifacts>/variant-b.png
```

## Naming discipline

Good: `-s=checkout-flow`, `-s=github-auth`, `-s=dashboard-smoke`.
Bad: `-s=s1`, `-s=test`, `-s=temp`. Generic names collide across worktrees and parallel sessions.
