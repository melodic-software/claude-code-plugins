# Melodic Software Claude Code plugins

A public [Claude Code](https://code.claude.com/docs) plugin marketplace of reusable, repo-agnostic
skills, hooks, and agents. Each plugin works in any repository, and consumers customize it without
editing the plugin itself.

## Use this marketplace

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install <plugin-name>@melodic-software
```

Browse and manage plugins with `/plugin`. To refresh after updates, run
`/plugin marketplace update melodic-software`.

An install from GitHub is a copy keyed on the plugin's `version`, so a change reaches it only when a
release raises that version. Every catalog entry here uses a `git-subdir` source pinned to a `dist`
commit, so even a marketplace added from a local clone installs a copy of that commit. To force a
fresh copy without waiting for a release, run `claude plugin uninstall <name>@<marketplace>
--keep-data`, then `install` and `enable` (`--keep-data` preserves `${CLAUDE_PLUGIN_DATA}` but
uninstall drops stored `pluginConfigs`). For local iteration on a clone, load the working tree
directly with `claude --plugin-dir ./plugins/<name>` (or `./plugins` for all plugins) and pick up
edits with `/reload-plugins`.

A plugin whose catalog entry sets `defaultEnabled: false` installs disabled. Enable it with
`/plugin enable <plugin-name>`.

### Enable plugin suggestions for an organization

Some catalog entries declare `relevance` signals, so Claude Code can suggest the plugin when a
session's work matches. Suggestions appear only after an administrator allowlists the marketplace in
managed settings. This block declares the marketplace source and allowlists it:

```json
{
  "extraKnownMarketplaces": {
    "melodic-software": {
      "source": {
        "source": "github",
        "repo": "melodic-software/claude-code-plugins"
      }
    }
  },
  "pluginSuggestionMarketplaces": ["melodic-software"]
}
```

The rules for this block are in
[Recommend plugins for your org](https://code.claude.com/docs/en/plugins/relevance).

### Cloud sessions (safety and cost)

This repository keeps cloud sessions and routines off for work and state because accounts rotate and
a cloud environment belongs to one claude.ai account (owner decision 2026-11-12). Where cloud
environments are used:

- Put no credentials in cloud-environment variables (the session can read them; use network secrets
  on plans that offer them).
- Default environments use **Full** network access; an account handling sensitive material uses
  **Custom** with the default package-manager allowlist plus `dot.net`, `aka.ms`,
  `builds.dotnet.microsoft.com`, and `download.visualstudio.microsoft.com`.
- Add a claude.ai connector only on a vendor plan with a fixed cost and no automatic overage or
  top-up (Perplexity bills the chosen API organization, not a consumer subscription).

## Find a plugin or skill

- [Skill cheat sheet](docs/skill-cheat-sheet.md): from what you are doing to the skill that does it.
- [Plugin catalog](docs/catalog.md): every plugin by category, generated from the manifests.
- [Catalog taxonomy](docs/catalog-taxonomy.md): the categories the catalog uses.

## What this marketplace publishes

This repository is the only authoritative listing of what this marketplace publishes: the plugins in
`plugins/` on the default branch, listed machine-readably in
[`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json). No plugin here ships an MCP
server; first-party custom MCP servers (`miro`, `sql-server`) live in
[`melodic-software/tools`](https://github.com/melodic-software/tools/tree/main/servers).

Some third-party directory sites credit this publisher with skills that have never existed here. If
a skill credited to this marketplace is not in `plugins/` on the default branch, it is not ours.
Install from the source above, not from a mirror or directory listing. This repository does not
maintain entries on third-party lists such as
[awesome-ai-plugins](https://github.com/hashgraph-online/awesome-ai-plugins) and declines requests
to add them.

## Contributing

| Path | Holds |
|---|---|
| [`docs/plugin-philosophy.md`](docs/plugin-philosophy.md) | Design policy, naming, component stances, extensibility, setup contract, and convention registry. A new plugin passes the [security review](lib/references/plugin-security-review.md). Iterate locally with `claude --plugin-dir ./plugins/<name>` (or `./plugins`), `/reload-plugins`, and `claude plugin validate` |
| [`scripts/README.md`](scripts/README.md) | Validating a change before you push: clone setup, affected tests, hygiene gate map, and the check-script contract |
| [`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md) (the organization's), [`REVIEW.md`](REVIEW.md) (what this repository adds, read by CI reviews) and [`docs/review/`](docs/review/README.md) | Review criteria |
| [`docs/official-docs.md`](docs/official-docs.md) | Where to find the official Claude Code docs, and how to cite them |
| [`shared-files.json`](shared-files.json) | The standards commit and paths used by [the fetcher](https://github.com/melodic-software/standards/tree/main/components/shared-files). Run `sh scripts/prepare-shared-files.sh` for a local checkout. |
| `lib/` and [`scripts/plugin-bundles.d/`](scripts/plugin-bundles.d/) | Edit local helpers in `lib/`. The assembler puts local and fetched helpers into complete plugins on `dist`. |
| `prompts/` | Launch-prompt templates to fill in and paste into a session |
| [`GLOSSARY.md`](GLOSSARY.md) & [`GLOSSARY-MAP.md`](GLOSSARY-MAP.md) | Words no single plugin can settle, and the index of every glossary in this repository |
| `.github/` | Workflows and the policy files they read |

## License

[MIT](LICENSE).
