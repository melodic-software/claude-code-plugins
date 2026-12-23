# `/harness-ops:observability` privacy filter

Redaction at output time. The sources are Claude Code's own OTEL export and session transcripts, which can carry prompt text, tool input and command bodies; this filter keeps them out of any report.

## Hard rules

| Field / pattern | Action | Reason |
|---|---|---|
| `subject` containing path | KEEP | Path is intended signal, leak risk is low, debugging value high |
| `subject` containing full command (`>50 chars` AND containing `\|`, `&&`, `&`, `>`, `<`) | REPLACE with first token + `[truncated]` | Hook bug, should never have logged full cmd; defensive trim |
| `cwd` field | KEEP | Already a path |
| Field values matching env-var deny list (see below) | REPLACE with `[redacted-env]` | Catches accidental env-var-as-subject |
| A token-shaped string: 32 or more characters without `/`, at least one a digit; or 32 or more with `/` that mix upper case, lower case and digits | REPLACE token with `[redacted-token]` | Catches accidental secret leak |
| File contents excerpts | REMOVE | Should not appear in any source; if present, hook bug |
| Prompt text snippets, assistant messages, tool input and output, and OTEL body or `tool_parameters` content | REMOVE | Transcripts always hold them, and the OTEL store holds them at the content-capture tiers; a report never repeats them |

## Env-var deny list (literal field-value match)

Strings matching any of these names trigger redaction of the **value**:

```text
AWS_SECRET_ACCESS_KEY  AWS_SESSION_TOKEN
GITHUB_TOKEN  GH_TOKEN  GITHUB_PAT
ANTHROPIC_API_KEY  OPENAI_API_KEY  PERPLEXITY_API_KEY
MIRO_API_TOKEN  AZURE_*_KEY  AZURE_*_SECRET
DATABASE_URL  CONNECTION_STRING
*_PASSWORD  *_SECRET  *_TOKEN  *_KEY
```

Case-insensitive substring match on the **field name** if reading structured data. For free-text fields, match the **value** against shape heuristics (length + character class).

## Redaction implementation

Pipe the finished text through `scripts/redact.sh` before showing or writing it, never the raw
JSONL input. The rule is [`scripts/redact.jq`](../scripts/redact.jq), which
`scripts/hook-transcript-timing.sh` also uses: credential assignments and flags, URL userinfo,
token-shaped strings, and control and bidi characters. It needs `jq`; without it, do not show the text.

## What is never redacted

- File paths (the whole point of `subject` is path-anchored signal), unless the path matches a
  token rule above
- Hook names, event names, exit codes, durations
- Commit SHAs printed short (`git rev-parse --short`), session ids printed as their first 8 characters,
  and branch names under 32 characters or without a digit. The filter removes the longer forms, because
  they have the shape of a token
- Cost/token totals (no PII)
- Statusline payload: we treat it as carrying no user content; its fields are read live from [statusline: available data](https://code.claude.com/docs/en/statusline#available-data)

## Trust boundary

Session transcripts sit under the user's Claude Code config directory and hold the whole
conversation; the readers here take only the fields they name (hook labels and durations, skill
names, timestamps, session ids) and never a message body. They never leave the machine unless the
user explicitly shares the `/harness-ops:observability` report. The privacy filter assumes the
report may be shared (e.g., pasted into chat, attached to issue) and prevents the worst leaks.

Does not defend against:

- Adversarial hook authors deliberately writing secrets to `subject` (write-time deny list is the gate there)
- File contents already on disk in unrelated paths (out of scope)
- Memory feedback files in `~/.claude/projects/<slug>/memory/` containing user free-text (read selectively; see below)

## OTEL cold tier content boundary

The hot OTEL store keeps every attribute Claude Code sends, content included when its capture
flags are on. Two switches decide what compaction carries into cold Parquet:

| Switch | Covers | Default | Effect |
|---|---|---|---|
| `CC_OTEL_COLD_KEEP_USER_PROMPTS` | `user_prompt` bodies, the logs `prompt` and spans `user_prompt` columns, the `prompt` and `prompt_text` attributes | scrubbed | `=1` keeps them |
| `CC_OTEL_COLD_KEEP_CONTENT` | every other content-class column: response and model-output text, tool payloads (`content`, `output`, `diff`, `new_context`, `tool_input`, `tool_parameters`), command strings (`full_command`, `bash_command`), error text (`error`), configuration text (`hook_definitions`, `hook_matcher`, `system_prompt_preview`, `user_system_prompt`, `managed_settings_settings`), `user_email`, and absolute paths (`file_path`, `body_ref`, `workspace_host_paths`, `managed_settings_helper_path`) | kept | `=0` NULLs those columns and scrubs their attributes from the raw JSON |

Cold files live `CC_OTEL_COLD_RETENTION_DAYS` (default 30, `0` keeps them forever) past their
compaction, and with the default a cold file holds whatever content the capture flags let
through, absolute paths with the username among it. Set `CC_OTEL_COLD_KEEP_CONTENT=0` where cold
files may be shared or kept long. A compaction cannot be
undone: content it scrubbed is gone from cold. Files compacted under a keep switch are cleaned
with `prune-otel-store.sh --scrub-cold` run under the scrubbing switch. The authoritative column
lists are the `COLD_*_PROMPT_KEYS` and `COLD_*_CONTENT_*` constants in `../otel/prune-compact.sh`, which enforces them.

## Memory feedback handling

When reading `~/.claude/projects/<slug>/memory/feedback_*.md` for the calibration signal (section 6 of data-sources.md), only count occurrences, never include feedback text in output. Format:

```text
"<N> dismissals matching 'side observation' / 'noticed' / 'mentioned'"
```

Never:

```text
"User dismissed: '<actual feedback content>'"
```

## Recheck triggers

- New env-var pattern lands in `settings.local.json` or workflows → add to deny list
- Hook author proposes logging richer subject → require write-time redaction in their hook before merge
- ccusage MCP starts returning prompt previews (it doesn't today) → add filter

## Cross-references

- Write-time enforcement: the consumer's hook emitter owns what lands in `subject`, so keep it path-only (no content, no URLs with tokens)
