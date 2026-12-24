# audit-skill-visibility: auditing the installed fleet

`--plugins-root` measures a directory. To measure what is actually installed
instead, read the plugin manifest:

```bash
python3 "<plugin-root>/skills/audit-skill-visibility/scripts/audit_skill_visibility.py" \
  --installed --sources-file '<sources-file>' --diagnostics-dir "<plugin-data>/diagnostics"
```

`--sources-file` (`''` when unrendered) picks the configuration directory, its first local source's; name each gap the report's `header` lists, with its retry, first. It reads `~/.claude/plugins` by default (pass a directory to `--installed` to
point elsewhere). The two answers differ on purpose: a checkout can hold
plugins that are not installed, so the repo count and the installed count
disagree. Neither number is wrong; they answer different questions.

**The manifest lists one entry per install scope, not per plugin.** A
marketplace installed at both `project` and `user` scope carries two entries
per plugin. This resolves to one entry per plugin, and the report states both
numbers so the collapse is auditable. Counting entries would inflate the fleet
and, since the fleet is the denominator, roughly double the reported overflow.

Where a plugin is installed at more than one scope, resolution loads the highest-precedence
*applicable* record. The scope order and its record live in this plugin's own
[`skills/plugins/context/scope-semantics.md`](../../plugins/context/scope-semantics.md). The nearest
docs section, [settings: settings precedence](https://code.claude.com/docs/en/settings#settings-precedence),
ranks settings files and names no install records. Getting it wrong is not cosmetic: plugins pinned
at different versions across scopes can ship different skill *sets* and different `description` text. Superseded records are
listed under **Fleet resolution** so a pin being outranked is visible.

Applicability matters as much as precedence: `project` and `local` records load
**only** in the `projectPath` they name, so another project's records are
excluded and reported rather than counted. Current project comes from
`CLAUDE_PROJECT_DIR`, falling back to the working directory.

A marketplace whose source is a local `directory` loads from that **checkout**,
not from either cached `installPath`. Verified by a skill executing out of the
marketplace directory; the docs' account: [in-place and copied plugins](https://code.claude.com/docs/en/plugins/loading#in-place-and-copied-plugins). For those, the plugin's root comes from the catalog's
declared `source`, since `plugins/<name>` is the common layout but not a rule.

Whether each resolved plugin actually loads is read from `enabledPlugins` in the
same settings scopes the listing budget reads, merged per `plugin@marketplace` key across scopes
by the order in [plugin loading: find where a plugin is enabled](https://code.claude.com/docs/en/plugins/loading#find-where-a-plugin-is-enabled).
The `--settings` flag scope is unread from outside the session. A key set to `false`
makes every skill of that plugin `hidden`, with the scope file that supplied
the `false` as evidence. A key absent from every scope makes every skill of
that plugin `not-enabled` (cause `plugin-never-enabled`, remedy
`claude plugin enable <plugin>@<marketplace>`), with evidence naming any scope
that could not be read at all.

Verification record for that rule. Claim: an installed plugin loads only when
an `enabledPlugins` scope sets it `true`; `defaultEnabled` does not decide an
absent key at runtime. Basis: a fixture probe of `claude plugin list --json` on
Claude Code 2.1.280 reported disabled every installed plugin no scope named,
including one whose marketplace entry and one whose `plugin.json` set
`defaultEnabled: true`. The settings reference
(<https://code.claude.com/docs/en/settings-reference#enabledplugins>) says a
plugin with no entry at any scope falls back to its `defaultEnabled` value, and
the manifest reference (<https://code.claude.com/docs/en/plugins/manifest-reference#defaultenabled>)
agrees. Both contradict the measured runtime, so the engine follows the product
and each such row's `provenance` says so.

Every `enabledPlugins` value must be a Boolean. A settings file holding one
that is not contributes none of its `enabledPlugins` keys, `true` siblings
included, and the other scopes still decide each key it named. A key only
such a file names makes every skill of that plugin `hidden` (cause
`settings-file-rejected`), with evidence naming the file and the offending key.

Verification record for that rule. Claim: Claude Code rejects a settings file
whose `enabledPlugins` holds any non-Boolean value and reads its keys as if the
file set none. Basis: a fixture probe on Claude Code 2.1.280, with
`CLAUDE_CONFIG_DIR` and `HOME` under a scratch directory: `claude plugin list
--json` read a `true` disabled beside a `"yes"` (or `1`) in the same user file,
a project file holding one lost its `false` to the user file's `true`, and
`claude doctor` listed the value under "Invalid settings". The settings
reference types the key as an object of Booleans, and
<https://code.claude.com/docs/en/settings#fix-a-broken-settings-file> says a
value the schema rejects skips the file, without naming this key. As of
2026-09-28. Recheck trigger: a Claude Code release that changes
`claude plugin list`'s answer for a `true` beside a non-Boolean value, or that
doc section naming per-entry handling for `enabledPlugins`.

A scope file that exists but cannot be read or parsed could
have set any key at its own precedence, so plugins whose answer would come
from below it read `unknown`, with that file named in the remedy. Only
`--installed` assesses this: a checkout is not an install, so a
`--plugins-root` run reports reachability as `not-assessed` once for the run.

Skills synced from claude.ai are counted from
`<config>/skills/synced/<organizationUuid>_<accountUuid>/`, one folder per account that has signed
in. Only the folder of the `oauthAccount` in `~/.claude.json` loads, and its skills list as
`anthropic-skills:<name>`. With no readable signed-in account none are enumerated, and a listing
capture is the only way to count them. As of Claude Code 2.1.289 no docs page states this layout: the prefix is
in the shipped binary, and the signed-in account's folder matched the nine synced entries a session
listed. Recheck trigger: a release note that names synced skills.

`--render json` swaps the Markdown report for the machine-readable model, and
`--now <RFC3339>` pins the clock the horizon is measured against.
