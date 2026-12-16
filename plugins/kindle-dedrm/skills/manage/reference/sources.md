# Upstream source inventory

Every URL this skill depends on, with purpose, drift signal, and last-fetched fingerprint. The `update` action walks this file and reports which sources drifted.

## Primary tutorial

| Field | Value |
|---|---|
| URL | `https://techy-notes.com/drm-removal-from-kindle-ebook-purchases-old-method/` |
| Purpose | Former procedural source (article removed upstream; the key claims below are unverified, see the notes after this table) |
| Drift signal | HTTP status of the slug (`scripts/check-drift.sh`); the body is not diffable |
| Last-fetched | 2026-05-10 (at the prior URL) |
| Last-fetched key claims | (a) Kindle for PC 2.8.0(70980) is the only working version; (b) DeDRM_tools v10.0.14+ pre-release required; (c) Kindle_Key_Finder 2026.04.28.JH zip is current; (d) KFX Input plugin from Calibre's "Get new plugins" catalog |

**The article was removed upstream (probed 2026-08-31).** `drm-removal-from-kindle-ebook-purchases-old-method/` returns HTTP 404, with and without the trailing slash, under a browser user-agent, and its prior slug `remove-drm-from-kindle-ebooks/` returned 404 when probed on 2026-07-19. The site root still returns 200, and the Wayback Machine holds no snapshot of the article. The key claims above were read on 2026-05-10 and nothing has re-derived them since, so treat them as unverified. The `update` action has no article to read for a current Key_Finder zip URL; it HEAD-probes the pinned direct zip URL in `reference/versions.md` instead, and that probe is the only live drift signal for this source. Propagate any new pin there. The epubor secondary below is the only tutorial that can still be read. *Recheck trigger:* a replacement article for the Kindle-for-PC + KFXKeyExtractor route appearing on the site, an archived snapshot appearing, or the epubor secondary contradicting a recorded claim.

## Secondary tutorial (cross-check)

| Field | Value |
|---|---|
| URL | `https://www.epubor.com/kindle-kfx-key-extractor-download-and-how-to-extract-key-from-kindle-kfx.html` |
| Purpose | Cross-check the techy-notes procedure; alternative if techy-notes goes down |
| Drift signal | Page body diff |
| Last-fetched | 2026-05-10 |
| Last-fetched key claims | (a) Kindle for PC 2.8.0–2.8.3 supported; (b) DeDRM v10.0.18 referenced (older than Satsuoni's current pre-release); (c) KFX Input v2.31.0; (d) KFXArchiver283.exe + manual command-line invocation pattern |

Reference material when techy-notes diverges. Lower priority for drift action.

## Kindle for PC installer

| Field | Value |
|---|---|
| URL | `https://kindleforpc.s3.amazonaws.com/70980/KindleForPC-installer-2.8.70980.exe` |
| Purpose | The pinned 2.8.0.70980 binary |
| Drift signal | HTTP HEAD non-200 (Amazon revoked) |
| Last-fetched | 2026-05-10 (HTTP 200, 285 MB) |
| Auth | None, public S3 bucket |

If Amazon revokes the URL, this skill is significantly compromised. An alternate mirror is then required (web.archive.org is one option, but binary availability isn't guaranteed). Document any alternate mirror in `reference/versions.md` with provenance notes.

## DeDRM_tools (Satsuoni fork)

| Field | Value |
|---|---|
| Repo | `https://github.com/Satsuoni/DeDRM_tools` |
| Releases API | `https://api.github.com/repos/Satsuoni/DeDRM_tools/releases` |
| Purpose | DeDRM_plugin.zip + KFX extractors |
| Drift signal | Latest pre-release tag differs from `reference/versions.md` pin |
| Last-fetched | 2026-07-19 |
| Pinned tag | See `reference/versions.md`, "DeDRM_tools (Satsuoni fork)". That file is the single home for the pin and its SHA256 |
| Auth | None for public read |

`gh api repos/Satsuoni/DeDRM_tools/releases` (jq filtered) returns the live release list. Fork ships pre-releases as the user-facing channel. The most recent `prerelease: true` tag is the one to pin.

## Kindle_Key_Finder zip

| Field | Value |
|---|---|
| URL pattern | `https://techy-notes.com/content/files/<YYYY>/<MM>/Kindle_Key_Finder_<YYYY.MM.DD>.JH.zip` |
| Discovered via | Pinned direct URL (the article that linked it was removed, see below) |
| Purpose | Phase orchestrator that bundles tools + Python phases |
| Drift signal | HEAD-probe of the pinned direct zip URL (non-200 = revoked/rolled) |
| Last-fetched URL | `https://techy-notes.com/content/files/2026/04/Kindle_Key_Finder_2026.04.28.JH.zip` (still serving byte-identical zip, SHA-verified 2026-07-19) |

Date in URL rolls forward when the author publishes a new build. The tutorial article that linked the zip was removed upstream (see Primary tutorial), so the drift check HEAD-probes the pinned direct URL, and a new build's URL has to be found by hand before updating the pin.

## Calibre

| Field | Value |
|---|---|
| URL | `https://calibre-ebook.com/download` |
| Purpose | E-book manager; host for plugins |
| Drift signal | None tracked (Calibre updates frequently and is forward-compatible with the plugins) |

Calibre version not pinned. User installs latest. If a future Calibre release breaks the plugin contract, document in `reference/troubleshooting.md`.

## Python

| Field | Value |
|---|---|
| URL | `https://www.python.org/downloads/` |
| Purpose | Runtime for Kindle_Key_Finder phase scripts |
| Drift signal | None tracked (any Python ≥ 3.6 works; standard library only) |

Avoid Microsoft Store version (sandboxed, blocks file access). `Run_keyfinder.bat` filters this out automatically.

## Drift report format

`scripts/check-drift.sh` produces output like:

```text
[OK]      Kindle for PC installer URL          (HEAD 200, 285 MB unchanged)
[OK]      DeDRM_tools latest pre-release       (tag matches the pin in versions.md)
[OK]      Kindle_Key_Finder zip URL            (HEAD 200 on the pinned direct URL)
[STALE]   Tutorial article                     (HTTP 404; article removed upstream)
[OK]      Local downloads                      (SHA256 matches versions.md for files present)
```

The tool-support matrix has no automated probe. If one is wanted, add it under "How to add a new
source" rather than showing it as existing output.

User then decides:

- For `STALE` entries → confirm re-pin → apply it per [`SKILL.md` "Action: update"](../SKILL.md#action-update) (checkout only; installed form stops)
- For `UNREACH` entries → manual research; possibly find alternate source

## How to add a new source

When this skill grows to track a new upstream:

1. Add a row to this file with URL + purpose + drift signal.
2. Add a probe to `scripts/check-drift.sh` that prints `[OK]` / `[STALE]` / `[UNREACH]` through its `ok`, `stale` and `unreachable` helpers.
3. If the source has a version, pin it in `reference/versions.md`.
4. Reference it from the relevant action in `SKILL.md`.
