# Loop-layer invariants: telemetry and instance identity: comment

**Telemetry comment.** Each lane **instance** maintains exactly **one** status comment on a
tracking item, identified by a machine sentinel marker and **edited in place** every cycle, never a
second comment for that instance. The unit is the writer identity, not the lane type: N concurrent
instances of one lane legitimately hold N sentinel-identified comments on that lane's telemetry
item, one each, and no instance ever edits another's.
`harness-ops`'s `telemetry-upsert.sh` is the interim home of this contract and a compatible reader
(`/work-items:morning-brief` reads the same surface); an installed plugin cannot invoke a sibling plugin's
script, so each lane **inlines** the small `gh api` upsert and the coupling to `harness-ops` stays
one-directional. An inlined upsert is bound by the `@path`-as-body rule in `/harness-ops:lanes`,
section "Never pass a body as an `@path` string" of its `context/per-cycle-scripts.md`, and encodes that rule mechanically in its own
block as three checks. A **pre-write gate** refuses a body that is empty, a literal `@path`,
not sentinel-prefixed, or under a 16-byte payload floor measured below the sentinel line, before any
API call. The **write's own exit status** is then checked, because a failed write leaves the previous
cycle's body in place, which a read-back running regardless would accept. A **post-write read-back**
re-reads what the write stored, the only check that sees a write which reported success and stored
something else. Every branch that ends without a verified body reports UNREPORTED and skips the
duplicate-supersede pass, so a cycle whose own write is unproven never tombstones a racing session's
comment; carry that forward, since stderr does not survive the session. Known limits inherited from
the wrapper: a PATCH that succeeds while storing the previous body still verifies, and the read-back
proves *some* well-formed telemetry is present, not *this* cycle's. Not replicated inline: the
64 KiB cap, the body-file containment checks, retries, and the wrapper's distinct non-zero exits.
Every inline branch exits 0.

**Lane-instance identity.** The marker names the **writer**, not the lane type. A marker
that names only the lane makes two concurrent instances resolve one comment and clobber each other's
durable state under last-writer-wins, so one machine's adaptive cap and streaks overwrite
another's. The marker therefore carries a lane-instance suffix, the lane-type marker becoming its prefix:

```text
MARKER="<lane-marker>@<lane_instance>"
```

`<lane_instance>` is resolved from launch config, defaulting to a random id made once and kept in
the plugin data dir when unset (never the hostname, which the public marker would publish) (headless-config floor: never block on an interview, log the assumption). It
must be **stable across restarts**, since durable state is precisely what survives a `/loop` expiry
or a cycle-budget relaunch, and **distinct across concurrently running instances**, so two lanes on one
machine must each be given an explicit id. It is operator-supplied text interpolated into a shell
string and a `jq` program, so every lane **validates it before use** against
`^[a-z0-9][a-z0-9-]{0,31}$`, rejecting outright and never sanitizing-and-continuing, and the
validation lives in the lane's own
executable block, not only in this prose. The value appears verbatim in tracker comments; an
operator who does not want a machine name published in a public tracker sets an opaque id.

The instance is reported on its **own `instance:` line** in the cycle report, never appended to the
`lane:` line: `morning-brief`'s lane capture is `[a-z0-9_-]+`, which would silently truncate a
suffix at the `@` and report the lane as if nothing were partitioned. Rendering one row per instance
is that reader's own follow-up; emitting the field is this contract's obligation.

Only the *instance* is new. The other two components of the (repo, lane, instance) identity already
hold by construction: the comment lives on one issue in one repository, and the telemetry item is
per-lane. The **issue marker is not touched**. The lanes and their readers find the open `recurring`
telemetry issue by a marker in its body (`<!-- harness-ops:lane-telemetry marker=<lane> -->` as line
1), never by its title (`Track <lane> loop-lane telemetry` when a lane creates it), so the instance
suffix goes on the comment marker only.
