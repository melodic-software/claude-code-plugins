# lane-transcripts

Pulls sealed CI lane transcripts (`upload-lane-transcript`, 7-day retention) into a private local
sink, decrypts them with the private key, and collects lane-outcome records and summaries. See
[`pull.mjs`](pull.mjs), [`overlap.mjs`](overlap.mjs), [`lifecycle-columns.mjs`](lifecycle-columns.mjs),
and [`store.mjs`](store.mjs) for CLI flags, budgets, retry limits, and retention thresholds. Needs
Node 22+, signed-in `gh`, and `unzip`.

## Operational constraints

- **Manual schedule, serial execution:** nothing schedules the puller. Run `pull` within GitHub's
  7-day artifact retention window, then `pull-outcomes` (never concurrently, as both rewrite
  `metrics.jsonl`). Run `pull-outcomes` even when `pull` failed; it needs no private key:

  ```bash
  vault-exec --env LANE_TRANSCRIPT_PRIVATE_KEY=lane-transcript-private-key -- node scripts/lane-transcripts/pull.mjs pull
  node scripts/lane-transcripts/pull.mjs pull-outcomes
  ```

- **Per-name artifact listing:** `pull.mjs` lists artifacts one name at a time because GitHub's
  repository-wide artifact listing returns HTTP 500 for this repository. New transcript upload
  job-ids must be added to `TRANSCRIPT_JOB_IDS` (checked by `pull.test.mjs`) and must not embed
  unbounded values like issue numbers. Custom partition lists passed via `on-scan-architecture.yml`
  are not pulled.
- **Fork runs are skipped:** `LANE_TRANSCRIPT_PUBLIC_KEY` is public, so a fork's run could seal a
  record that decrypts cleanly; successful decryption does not prove origin.
- **Sink contract and cost fields:** layout and fields are owned by
  [`lib/references/lane-transcripts.md`](../../lib/references/lane-transcripts.md) (DuckDB views in
  `plugins/harness-ops/skills/observability/otel/lane-runs.sql`). Cost fields record the CLI's own
  estimate rather than billing ([track your costs](https://code.claude.com/docs/en/costs#track-your-costs));
  the owner's observability decision covers keeping them in this private sink (#7676 left published
  per-run cost and token fields to other issues).
- **Concurrency report limits (`overlap.mjs`):** `created_at` is artifact creation time, so run
  starts (`created_at - duration_ms`) are inferred rather than measured, and legs uploading no
  transcript are omitted. State both limits when reporting peak concurrency. The report proposes no
  cap; the owner records a cap decision before enforcing one.

## Lifecycle map columns

[`lifecycle-columns.mjs`](lifecycle-columns.mjs) outputs JSON cells for the Work per run and Skill
use columns of [`lib/references/lifecycle-map.md`](../../lib/references/lifecycle-map.md); a person
pastes them into the map so reruns never auto-edit it.

- `work` needs only `gh` and can run in a lane (cost is omitted from `cell` per
  `scripts/check-cost-figures.sh`).
- `skills` reads already-decrypted transcripts from the local sink, never touches the private key,
  and refuses to run under `CI`/`GITHUB_ACTIONS` (attended local step only).

## Key setup

The X25519 key pair ([`envelope.mjs`](envelope.mjs)) stores its private key in Key Vault
`kv-melo-github-prod` as `lane-transcript-private-key`, mapped by `.chezmoidata/vault-secrets.yaml`
for `vault-exec`.

Generate or rotate from the repository root on WSL (`az` is a Windows binary, so `wslpath -w`
bridges `$XDG_RUNTIME_DIR`; `-o none` prevents `az` from printing the secret):

```bash
umask 077 && node scripts/lane-transcripts/keygen.mjs --private-key-fd 3 3>"$XDG_RUNTIME_DIR/lane-transcript.key" >"$XDG_RUNTIME_DIR/lane-transcript.pub" && az keyvault secret set --vault-name kv-melo-github-prod --name lane-transcript-private-key --file "$(wslpath -w "$XDG_RUNTIME_DIR/lane-transcript.key")" -o none && gh variable set LANE_TRANSCRIPT_PUBLIC_KEY -R melodic-software/claude-code-plugins <"$XDG_RUNTIME_DIR/lane-transcript.pub"; rm -f "$XDG_RUNTIME_DIR/lane-transcript.key" "$XDG_RUNTIME_DIR/lane-transcript.pub"
```

Store the private key before updating `LANE_TRANSCRIPT_PUBLIC_KEY` so CI never seals to an unstored
key. Transcripts sealed under a rotated key count as `sealed_mismatch` until they expire.
