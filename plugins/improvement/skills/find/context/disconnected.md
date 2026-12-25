# disconnected: built-but-unwired capability scan (Tier 0, evidence rung 3)

Run this scan on every invocation, before proposing any net-new build, whether or not the prompt
asks about existing code. A capability that is already built but never wired up is often the
cheapest candidate in the target: the work left is wiring, not building.

Every probe runs against the target root (resolved per `SKILL.md` "Repositories") via the
zero-dependency, read-only Stage 1 script `<plugin-root>/skills/find/scripts/disconnected.mjs`,
which emits a `candidate-handoff/v1` JSON envelope.

## Step 0: run Stage 1

```bash
node "<plugin-root>/skills/find/scripts/disconnected.mjs" --repo "<target-root>" --json --unattended
```

Flags:

- `--repo <path>`: target repository read root (default `.`).
- `--json`: emit one `candidate-handoff/v1` envelope on stdout.
- `--unattended`: strictly non-interactive; missing prerequisites (such as unrecognized languages)
  emit a `gaps[]` entry and exit `0`.
- `--max-files <n>`: cap scanned files (default `2000`; reaching the cap emits a
  `file-limit-reached` gap so partial coverage stays visible).

The scan covers the whole target root. When the target scope is narrower, drop every candidate
located outside its surfaces before opening a file that the candidate cites.
When checking manually without Stage 1 scripts on a narrowed target, inspect only the mapped
surfaces and leave unrelated sibling directories (including their READMEs) unopened.

Omit `--json` for a concise human-readable summary. The script is strictly read-only and never
writes files inside the target repository.

## The five shapes

| Shape | How Stage 1 finds it | Disconnected when |
|---|---|---|
| Defined but unreferenced code | When `code-tidying:audit-dead-code` ran as a scan input (`SKILL.md` "Two-stage delegation facade" and `context/delegation-funnel.md`), merge its dead and uncertain candidates. Otherwise `disconnected.mjs` resolves languages from the target repository and checks exported declarations and imports across non-test code | The symbol is imported but never referenced in the file, or exported with zero non-test references outside its file. Symbols whose only callers are tests are flagged with that fact in the citation |
| Written but unread store | `disconnected.mjs` scans SQL `INSERT`/`UPDATE` writes and KV/cache/queue/event literal writes, then checks for matching `SELECT`/`FROM`/`JOIN` or reader/consumer calls | Writes exist in non-test code and zero reads do |
| Dark feature flag | `disconnected.mjs` reads flag configs (`flags.json`, `*flags*.ya?ml`, `settings.json`/`config.json` flag sections, `.env.example` flag keys) for flags defaulting to off (`false`, `0`, `off`, `disabled`, `rollout: 0`) and locates code references | The flag defaults to off and gates existing code or remains unused |
| Permanently-on / 100%-rolled-out stale flag | `disconnected.mjs` detects flags set to `true`, `on`, `enabled`, `rollout: 100`, or `status: "rolled_out"` | The flag is permanently on and is not marked as an ops kill-switch via config (`kill_switch`, `type: "kill-switch"`, `category: "ops"`, `permanent: true`) or adjacent comment (`kill-switch`, `ops switch`, `circuit breaker`, `do not remove`) |
| Dead config / env key | `disconnected.mjs` extracts declared key names from `.env*`, `*config*.schema.json`, config manifests, and compose `environment:` blocks and checks non-test code reads. On `.env*` files, `extractConfigKeysOnly` discards everything from `=` onward as each line is parsed, so secret values are never stored, logged, or quoted | The key is declared with zero non-test code reads (excluding implicit runtime/OS env vars such as `PATH`, `HOME`, `NODE_ENV`, `CI`) |

Entry points are referenced from outside the scope, so `disconnected.mjs` skips package `main` /
`exports` / `bin` targets and standard entry-point filenames (`index.*`, `main.*`, `cli.*`,
`__init__.py`, `lib.rs`). Generated files (`.gitattributes` `linguist-generated`/`linguist-vendored`
or generated headers) count as neither callers nor candidates. A target that itself sits entirely
under a `test` or `fixtures` path is scanned as ordinary code.

## Language forms

The languages come from the repository, never from a fixed single-ecosystem assumption. Stage 1
reads ecosystem records (`docs/conventions/ecosystems/*.yaml`) and the target files themselves per
[`reference/ecosystem-resolution.md`](../../../reference/ecosystem-resolution.md). The scan asks
nothing and writes no record. When files have unrecognized extensions, `disconnected.mjs` skips the
defined-but-unreferenced probe for them and emits a `language-unresolved` entry in `gaps[]` (and
`status: "gap"` if no recognized source, flag, or config files exist).

## Citation shape

Each candidate carries its name, location, and state on one line at evidence rung 3 (confidence
capped per `ranking.md`):

- `formatInvoicePdf` (`src/billing/routes.ts:2`): imported, never called, so `src/billing/pdf.ts` is unused (rung 3)
- `audit_log` table (`src/jobs/sync.js:40`): written with 0 `SELECT`/`FROM`/`JOIN` reads (rung 3)
- `newCheckout` flag (`config/flags.json:4`): `false`, gates `src/app.js:7` (rung 3)
- `legacyBannerRollout` flag (`config/flags.json:5`): permanently on (`rollout=100%`), not marked as an ops kill-switch (rung 3)
- `DEAD_LEGACY_WEBHOOK_URL` key (`.env.example:2`): 0 non-test reads (values omitted) (rung 3)

Static reference matching only proves absence within the scanned tree, so carry all `gaps[]`
entries (such as dynamic dispatch or external readers noted in Stage 2) into the final report.

## Ranking

In Stage 2, group shapes that belong to one capability (an unused exporter, the flag that hides its
route, the audit table that route writes) into one candidate: "wire up the existing `<capability>`".
When another candidate, a plan, or the prompt proposes building the same capability new, rank the
wiring candidate ahead of it: the value is the same and the job is smaller. State that comparison
in the value-to-effort rationale. This ordering holds between those two candidates only; the
instrument-first rule (`ranking.md`) still takes rank 1 when it applies. Each disconnected shape
that matches no capability is its own candidate: wire it up, retire the stale flag/key, or delete
it, with the choice left to the interview.
