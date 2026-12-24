# Deterministic catalog slicing, verify-staleness, and report reconciliation

Use `<skill-dir>` as this skill directory (`plugins/harness-config/skills/audit-instructions`) and `<plugin-root>` as `plugins/harness-config`. Those are the paths in a marketplace checkout; in an installed plugin, take both, and the value of `${CLAUDE_PLUGIN_DATA}`, from the paths `SKILL.md` states.

## Catalog slicing (Phase B and Phase C)

Slice [reference/criteria.md](../reference/criteria.md) per lane so briefs carry only checks applicable to the lane's surfaces and target model:

```shell
python3 "<skill-dir>/scripts/slice-catalog.py" \
  --catalog "<skill-dir>/reference/criteria.md" \
  --surface <lane-file>... [--target-model <version>] [--opinion]
```

Slicing drops `I1-I5`, `I13`, `I14`, `I29`, `I31-I34`, `I40-I42` on memory-only lanes, `I43` on non-memory lanes, `I15` on per-surface lanes, and `OPINION` rows unless `--opinion` is passed. For Phase C verifiers, pass `--checks <I6,I10,...>` so each verifier sees only the rows its lane's findings cite.

## Verify-staleness markers (Phase C -> Phase D)

Stamp every per-lane `lanes/<id>.verify.md` (for lanes with non-`I33` proposals) and any class-batched `lanes/i33.verify.md` with the exact final line emitted by:

```shell
bash "<skill-dir>/scripts/lane-runs.sh" verify-marker --lane <id> --report <run-dir>/lanes/<id>.md
bash "<skill-dir>/scripts/lane-runs.sh" verify-marker --lane i33 --report <run-dir>/lanes/<lane1>.md --report <run-dir>/lanes/<lane2>.md
```

Before assembling in Phase D under `standard`/`strict`, pass only the lanes requiring per-lane verification (`--lane <id>` or `--lanes-from <file>`) plus any class-batched verifier (`--class-batch i33:<lane1>,<lane2>`), leaving clean and `I33`-only lanes out of per-lane `--lane` checks:

```shell
bash "<skill-dir>/scripts/lane-runs.sh" verify-check --run-dir <run-dir> \
  --lane <proposal-lane-id>... [--class-batch i33:<lane1>,<lane2>]
```

Any required lane or class batch reported `reverify` (`missing`, `incomplete`, `digest-mismatch`, or `stale-mtime`) must be re-verified (or refused) before Phase D proceeds.

## Per-lane extraction, reconciliation, and subagent-safe persistence (Phase D)

1. Run one extractor per lane returning JSONL rows with Phase C verdicts applied (`keep`, `demote`, `drop`), then compute authoritative counts and fail on any dropped or extra `Finding ID`.
   - When assembly runs inside a subagent, the subagent never calls `Write` on `report.md`; it returns the report body as text in its final response and the main session pipes that returned body through `reconcile-report.py --report -` before persisting:

   ```shell
   python3 "<skill-dir>/scripts/reconcile-report.py" \
     --extracted <run-dir>/lanes/*.extracted.jsonl --report - --json
   ```

   - When running directly in the main session, write `<run-dir>/report.md` and pass `--report <run-dir>/report.md`.

2. Resolve every exit-1 mismatch and have a critic verify the assembled table against the scripted counts.
3. Persist the reconciled report atomically from the main session via `persist-report.sh` (piping the returned body on stdin via `--report -` after subagent assembly, or passing `--report <run-dir>/report.md` after main-session assembly):

```shell
bash "<plugin-root>/lib/persist-report.sh" --plugin-data "${CLAUDE_PLUGIN_DATA}" --component audit-instructions --report -
```
