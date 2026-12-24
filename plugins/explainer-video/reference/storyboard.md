# Storyboard contract, version 1

A caller writes a `storyboard.json` and hands it to `/explainer-video:produce`. The file holds plain
data, never markup: the frame templates escape every string. For the reasons, and for what may change
under version 1, read
[ADR 0102](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/adr/0102-hand-produced-video-content-to-the-producer-as-a-data-only-storyboard.md).
For a working example with the `data` of most templates, read
[`scripts/fixtures/storyboard.json`](../scripts/fixtures/storyboard.json).

## Fields

| Field | Holds |
|---|---|
| `version` | `1` |
| `title` | the video's title |
| `chapters` | a list of `{id, title}` |
| `moments` | a list of the moments below, in the order they are shown |

A moment is one held frame, and a long list continues over more frames. It has at most one paragraph
of narration.

| Moment field | Holds |
|---|---|
| `id` | a name that no other moment has |
| `chapter` | the `id` of a chapter |
| `template` | a name from `TEMPLATES` in [`scripts/media_templates`](../scripts/media_templates/__init__.py) |
| `data` | the object that the template reads |
| `narration` | the text that is spoken and captioned |
| `covers` | a list of the changed files that the moment shows |

## What is refused

`stills.py` exits 2 and prints the rule that is broken for:

- a `version` other than 1, no moments, or a chapter without a string `id` and `title`;
- a moment with a missing or repeated `id`, an unknown `template`, a `chapter` that is not in
  `chapters`, `data` that is not an object, or `narration` that is not a string;
- empty or missing `narration` on any template but `title`;
- an `also-changed` moment with empty `covers`;
- a `screenshot` moment whose `data.image` or `data.sidecar` is missing or is not a relative path
  inside the storyboard folder. The sidecar is a file with the text that the image shows, for the
  secret scan.

## How long a moment is shown

A narrated moment lasts as long as its paragraph, or longer when its frames need more reading time.
In a video without audio, the length follows the number of words in `narration`, by
`captions_only_hold` and `captions` in [`scripts/defaults.json`](../scripts/defaults.json).
