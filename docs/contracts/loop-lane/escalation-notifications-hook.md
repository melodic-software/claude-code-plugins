# Out-of-band notification seam: hook

The local channels (OS toast, terminal bell/OSC 9, in the `autonomy` plugin's `lane-notify.sh`)
reach only an operator at the machine running the lane. The escalation record write gives a
consuming repo a deterministic trigger that reaches an operator who is not: a `PostToolUse` hook in the
consuming repo's own tracked `.claude/settings.json`, matched on the `Write` tool, filtered to the
record directory, with a `type: "http"` handler that POSTs the hook event's JSON, whose
`tool_input.content` carries the record, to the repo's chosen endpoint. Documented default shape:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Write",
        "hooks": [
          {
            "type": "http",
            "url": "https://alerts.example.com/lane-escalations",
            "if": "Edit(/.claude/lane-escalations/**)",
            "headers": { "Authorization": "Bearer $LANE_ESCALATION_WEBHOOK_TOKEN" },
            "allowedEnvVars": ["LANE_ESCALATION_WEBHOOK_TOKEN"],
            "timeout": 30,
            "statusMessage": "Notifying escalation webhook..."
          }
        ]
      }
    ]
  }
}
```

Every element is a first-party mechanism. The bullets state what the hook relies on; each specific
is read live at the pointer.

- **Pointer**: for the handler type, its fields and header interpolation, see
  [HTTP hook fields](https://code.claude.com/docs/en/hooks#http-hook-fields); for the `if` field,
  see [Common fields](https://code.claude.com/docs/en/hooks#common-fields) and
  [Read and Edit](https://code.claude.com/docs/en/permissions#read-and-edit); for the POST body,
  see [Common input fields](https://code.claude.com/docs/en/hooks#common-input-fields); for
  failures, see [HTTP response handling](https://code.claude.com/docs/en/hooks#http-response-handling).

- The hook is an `http` handler on `PostToolUse` in the consuming repo's project
  `.claude/settings.json`: per-consuming-repo configuration that no plugin ships. We rely on it as
  deterministic (it fires on the matched lifecycle event, no model judgment) and as carrying no
  claude.ai subscription or Remote Control dependency.
- The `if` field carries exactly one rule, in the `Edit(...)` form (never `Write(path)`), with a
  single leading `/` so it anchors at the settings source. Each worktree checkout carries its own
  copy of the tracked settings file, so we rely on the one tracked rule anchoring at each
  worktree's own root. That is an applied inference, not a documented guarantee.
- The secret rides only in a header whose variable is listed in `allowedEnvVars`, sourced from the
  operator's environment and never from the repo. We treat the `url` field as non-interpolating,
  an applied inference, which is why the endpoint URL is tracked config.
- **Egress note.** We treat the POST body as the full `PostToolUse` hook input, not just the
  record: alongside `tool_input` (the record's path and content) it carries session metadata, for
  example `session_id`, `cwd`, and `transcript_path`, which are absolute local paths and project
  identity. Configuring the hook is the consuming repo's deliberate opt-in to that egress; point
  the URL only at an endpoint trusted with it.
- We rely on a failed POST (a non-2xx response or a connection failure) being non-blocking: a dead
  endpoint never blocks a lane.

**Destination is the consumer's choice.** The URL is any HTTP endpoint the consuming repo
controls: a generic webhook receiver, an internal alerting service, or a relay that reshapes the
payload for a chat service (a Slack incoming webhook expects its own JSON shape and rejects the
raw hook payload, so Slack reach goes through a relay). Two non-deterministic layers may ride
alongside, never instead: the built-in `PushNotification` tool, and model-driven outbound send via
a chat plugin (UNVERIFIED here: confirm the plugin and its send capability against its own docs
before relying on it). The model decides when to call `PushNotification`, and its phone leg
depends on Remote Control, so we treat that leg as absent whenever any Remote Control requirement
or mobile-push setup step is unmet, including on a machine that turns feature-flag fetching off.
Only the http hook is the deterministic leg.
