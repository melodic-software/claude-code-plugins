# Hand produced-video content to the producer as a data-only storyboard

The review and education plugins hand video content to `/explainer-video:produce`, including pull
request text, diffs, and file names that are untrusted and can carry markup. Callers therefore write
a `storyboard.json` naming built-in frame templates with plain data, never markup. Templates escape
every string in one shared home instead of once per caller.

## Considered options

- **Ready-made HTML per moment:** rejected because every caller would build markup from untrusted
  text and have to get escaping right independently.

## Consequences

- The storyboard is a cross-plugin contract between independently updated plugins. Changes under
  `version: 1` are additive only; breaking changes require `version: 2`, and today's reader rejects
  any version other than 1.
- A moment no template supports requires adding or extending a template in `lib/media-render`, not
  caller-supplied markup.
- A `screenshot` moment without an accompanying text description is refused because the secret scan
  reads text, not pixels.

## Confirmation

Verified by [`test_media_templates.py`](../../lib/media-render/test_media_templates.py) and
[`test_media_timeline.py`](../../lib/media-render/test_media_timeline.py).
