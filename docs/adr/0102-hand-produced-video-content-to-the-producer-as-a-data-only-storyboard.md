# Hand produced-video content to the producer as a data-only storyboard

The review and education plugins hand video content to `/explainer-video:produce`, and some of it
comes from pull request text, diffs and file names, which are untrusted and can carry markup.
Callers therefore write a `storyboard.json` that names built-in frame templates and gives them plain
data, never markup. The templates escape every string, so escaping has one home instead of one per
caller.

## Considered options

- **The storyboard carries ready-made HTML for each moment.** Rejected: every caller would build
  markup from untrusted text, so each caller would have to get the escaping right.

## Consequences

- The storyboard is a contract between plugins that are installed and updated separately. A change
  under `version: 1` only adds; a breaking change needs `version: 2`, and today's reader refuses
  any version but 1.
- A moment that no template can show needs a new or extended template in `lib/media-render`, not
  markup from the caller.
- A `screenshot` moment without a text file of what the image shows is refused, because the secret
  scan reads text, not pixels.
