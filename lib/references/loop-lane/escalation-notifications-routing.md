# Out-of-band notification seam: routing

- **Pointer**: for the tool, see the `PushNotification` row of the
  [Tools reference](https://code.claude.com/docs/en/tools-reference) (the tool table sits under the
  page title, with no section of its own);
  for the phone leg's conditions, see
  [Remote Control requirements](https://code.claude.com/docs/en/remote-control#requirements) and
  [Mobile push notifications](https://code.claude.com/docs/en/remote-control#mobile-push-notifications);
  for the variables that turn fetching off, see
  [Features that need feature-flag fetching](https://code.claude.com/docs/en/env-vars#features-that-need-feature-flag-fetching).

**The hook binds to the session's project, never to the repository a lane targets.** The record
path is relative to the session's checkout, and the hook that fires is the one in that session's
loaded project settings. So a lane whose scope argument names a repository other than its own
checkout, a supported merge-lane mode, POSTs to the *launching* project's endpoint, and the
target repository's tracked hook is never consulted. That is the hook as specified rather than a
misconfiguration: "the consuming repo" is whichever project the lane session runs in, which is also
the project whose settings the harness loaded. **Running the lane from the target repository's own
checkout is therefore a requirement, not a preference, whenever that repository's endpoint is the
one that must hear**. A lane launched from a neutral directory or another repository's checkout
notifies that project's endpoint or nobody, and no configuration in the target repository changes
it. Writing the record into the target repository's tree instead would be strictly worse, not a
fix: the hook's `if` rule anchors at its own settings source, so a record written outside the
session's project matches no loaded rule and fires no hook at all, trading a
notification-to-the-wrong-endpoint for silence. Note the asymmetry with
policy resolution, which deliberately reaches the target repository's tracked file over `gh api`:
that is a read a lane performs, while the hook is fired by the harness from loaded settings, which
no lane can redirect.

**Degradation.** A consuming repo with no hook configured loses only the out-of-band leg. The
tracker escalation and the local notify are unchanged, and the record files are inert byproducts that nothing reads. A
closed laptop or a dead process emits no hook event at all; the record write covers a lane that is
running but unattended, and lane-down detection stays with the stop gate and telemetry freshness
([invariants-telemetry-comment.md](invariants-telemetry-comment.md)).

**A configured hook can also fail silently.** A header credential that does not resolve, or a
POST the endpoint rejects, can leave the hook failing on every escalation while the lane runs on
and surfaces nothing. Pointer: for header interpolation, see
[HTTP hook fields](https://code.claude.com/docs/en/hooks#http-hook-fields); for what a failed POST
does, see [HTTP response handling](https://code.claude.com/docs/en/hooks#http-response-handling).
Verify the leg
when wiring it, by writing a throwaway record file with the Write tool and confirming the endpoint
received the POST, and treat webhook silence across cycles that filed escalations as a
check-the-hook signal, never as proof of health.
