# Read guidance as an advisory index beside standards, through one reader

- Status: accepted
- Date: 2026-11-28
- Related: standards contract (`docs/contracts/standards/README.md`, version 2.0.0) sections
  [Guidance layer](../contracts/standards/README.md#guidance-layer),
  [Personal subscriptions](../contracts/standards/README.md#personal-subscriptions),
  [Concern file](../contracts/standards/README.md#concern-file-docsconventionsstandardsyaml) and
  [Versioning](../contracts/standards/README.md#versioning);
  [contract changelog](../contracts/standards/CHANGELOG.md);
  the reader `lib/org-standards.sh`;
  [melodic-software/standards](https://github.com/melodic-software/standards) (`guidance/` beside
  `standards/`); ADR 0139 (the plugin that loads it)

## Context

ADR 0139 leaves the plugin with no content, so the guidance needs a home, a way to reach every
session, and a rule for how much weight it carries. The standards contract already had a reader
that finds the org layer and personal subscriptions, checks trust, caches checkouts and prints a
confined index. It held one binding index per repository, and its settings file sat under
`.claude/`, where writes are permission-guarded.

## Decision

1. **Home.** A repository publishes guidance in a folder its `docs/conventions/standards.yaml`
   names with `guidance_dir`; no default folder is probed. For this organization that folder is
   `guidance/` in `melodic-software/standards`, beside `standards/`. A position becomes a binding
   rule by moving it into `standards/` in the same repository.
2. **One reader.** The existing reader prints a second index per layer, the printed guidance
   index, marked `kind: guidance` in its frontmatter: `org-standards.sh guidance` for the org
   layer and a fourth field on each `subscriptions` line. It has the same three columns,
   confinement and drift reports as a standards index. Consumers open only the paths the reader
   prints.
3. **Weight.** Guidance sits below every standards layer, personal ones included. On a clash the
   standard applies and the skill names the clash. Review cites guidance only as an advisory
   finding, never a blocker, and guidance never enters the review criteria.
4. **Source lists.** A person lists sources in their user-global index. A team list (in the org
   layer's concern file) and a repository list (in the current repository's concern file) use the
   same entry shape. A team or repository list is honored only when the owner of the repository
   holding it is in the person's `trusted_owners`, and the repository list is read from the default
   branch, never the working tree, so a branch cannot add a source.
5. **Trust per source.** `trusted_owners` is read from the user-global index only. A trusted
   owner's repository is read live from `main`; any other must be pinned to a full commit SHA
   reachable from a branch or tag. Private repositories load with the person's own git
   credentials, never through a prompt.
6. **Filter and settings file.** `surfaces` filters a source's rows in both of its indexes. The
   settings file is `docs/conventions/standards.yaml`; `.claude/standards.yaml` is reported as moved
   and not read.
7. **Contract 2.0.0.** The index format and the `Surface` ids are a public contract. Renaming
   `topics` to `surfaces` and moving the settings file are breaking, so the contract took a major
   version with no alias: an entry still naming `topics` is reported and skipped. In a source
   repository the new settings file ships first and the old one is deleted only after every host
   in use runs a 2.0.0 reader, so no window leaves the org standards unread.

## Alternatives considered

- **(a) A separate guidance repository with its own reader.** A second repository, clone list and
  loader for content the existing reader can carry. Not chosen.
- **(b) Guidance rows inside the standards index.** Loses the binding-versus-advisory line the
  review lane depends on. Not chosen.
- **(c) Read every source live.** Any owner's next commit would steer the subscriber's agents. Not
  chosen for untrusted owners.
- **(d) Keep `topics` as an alias for `surfaces`.** Leaves two spellings to maintain. Not chosen.

## Consequences

- Each layer can publish both kinds; a layer with neither is skipped.
- A `ref` change prints the diff of both indexes for the person who set the pin.
- Source kinds other than a GitHub repository (a local folder or file) are deferred until a source
  needs one.
- Every consuming plugin carries the 2.0.0 binding copy and bumps its major version with it.
