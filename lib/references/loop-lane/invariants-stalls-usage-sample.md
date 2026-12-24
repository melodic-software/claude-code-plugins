# Loop-layer invariants: stalls and usage sampling: usage sample

**Per-cycle usage sample (measure-only).** So that a cycle's share of the shared subscription
windows is measured, each lane records a `usage_sample` in
that same durable-state block every cycle, holding the two window percentages the rate-limits floor
([rate-limits-binding-contract.md](rate-limits-binding-contract.md)) already read that cycle plus each window's rise since the previous sample. The reading is
already in hand, so measuring costs nothing beyond the write. **The one permitted readback.** The
previous cycle's sample is read back for exactly one purpose: deriving the new sample's
`five_hour_delta_pct` and `seven_day_delta_pct` from its `five_hour_pct` and `seven_day_pct`,
covering each subtraction and the rollover comparison deciding whether that delta is written at all.
That derivation is the delta fields' only permitted consumer. Both deltas are kept, each independent
of the other, because an account may report only some of the windows, and the five-hour delta alone
left such an account with no rate measure. No other read is permitted, and no sample field reaches a
decision at any threshold, in a lane or in any gate a lane runs: not pacing, backoff, an adaptive or
item cap, a merge rung, admission, escalation, a warning, or a pause. **The delta measures the
preceding interval.** The guard reading is taken at cycle start, before that cycle's own work, so
`at` is the cycle-start observation time and each delta is the rise between the previous cycle's
reading and this one: it covers the interval **preceding** the cycle whose report carries it, and
that cycle's own consumption lands in the next cycle's sample. Read the series as a lagging one. Measure first; whether the data supports acting on it is a later,
separately decided question. Three properties bound that decision, stated here once and held by
citation from each lane body: the reading is a snapshot no fresher than the guard's staleness rule
allows, from a **machine-local**, last-writer-wins file that rate-limits's mod writes in
interactive and headless sessions alike, so an unattended lane samples wherever the guard is
installed and mods are on, and an empty sample means unobserved rather than zero; the figures are **account-scope**, so the three-lane topology means
concurrent lanes move the same windows and a per-cycle rise is one lane's own consumption only when
that lane is the sole active session; and they are a **percentage of a subscription window, not a
token count**, absent entirely for non-subscription auth. No lane claims a token count,
because we found no session-total token count readable at a cycle boundary. No lane claims a
per-lane cost either: the guard's snapshot carries no cost, and widening the snapshot is a
guard-side change this invariant deliberately does not make. Pointer: for the fields a session exposes, see
[Available data](https://code.claude.com/docs/en/statusline#available-data).
