---
bump: minor
---

### Added

- `/session-flow:audit-sessions observer --since <day> --until <day>` labels one window of observer findings. It extracts the events, samples them, builds packets, has labelers A and B label each event blind to each other, has C settle their disagreements blind, and reports label agreement and weighted shares. The run folder is under the plugin data folder, at `audit-sessions/observer/<since>_<until>/`.
- `skills/audit-sessions/scripts/observer_extract.py` has five commands:
  - `events` writes one event per `shown` row and per gate `observed`, `refused` or `deferred` row. Each event gets the delivery stratum its transcript shows: now append, now submit, next append, queue delivery, digest item, band only or gate observed. A finding appended while idle and held until the next prompt counts once, at its release; one never released is no delivery. Each gate event says whether a refusal would act on it, and `--refusal-eligible` keeps only those, the population the gate-refusal bar is measured on.
  - `packets` writes a full packet and a cut packet per sampled event. The cut packet ends at the finding's time and holds no urgency, route or delivered text, so `ideal_delivery` is judged without seeing the route.
  - `events` and `packets` pass finding, rule, evidence and transcript text through the store's secret redactor before writing, and write nothing when its rules fail to load.
  - `combine` merges one labeler's files into one set of labels, taking `ideal_delivery` only from the cut pass.
  - `rules` counts a label field's values per rule key, or per labeled rule family when the event has no key.
  - `adjudicate` lists A's and B's disagreements for C, then writes the final labels.
- `reference/observer.md` has a new "Measuring the observer" section. It covers the agreement bars, the gate-refusal, route-ceiling and queue-age triggers, and how often to run.
