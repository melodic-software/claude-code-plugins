# Artifact Persistence and Template Override

Shared operational contract for every `/songwriting` craft skill: where generated files go, and how
a consuming project overrides a bundled template. Author-neutral layout; the template-override path
is namespaced by author (`pat-pattison`) so a future author's templates layer independently.

## Where generated work persists

Named per-song work (title given, multi-session) persists under the consuming project's root.
Default layout (relative to `${CLAUDE_PROJECT_DIR}`):

| Artifact kind | Default path |
|---|---|
| Per-song work | `songwriting/songs/<slug>/` |
| Pre-title work (brainstorm / idea / fragment) | the song's `ideation/` subfolder |
| Line / section brainstorm output | the song's `variations/` or `worksheets/` |
| Daily practice | `songwriting/practice/<YYYY>/<YYYY-MM-DD>.md` |
| Broader research not tied to one song | `songwriting/research/<topic>.md` |
| Reusable rhyme inventories / audit checklists | `songwriting/shared/` |
| Writer voiceprint (register calibration; cross-song, not per-song) | `songwriting/shared/voiceprint.md` |

Per-song folder anatomy: `PLAN.md` / `BRIEF.md` / `LYRIC.md` / `ideation/` / `variations/` /
`worksheets/` / `research/` / `decisions/` / `journal/`. Slug = song title kebab-cased, lowercase,
no version qualifiers (`v1`, `final`, dates). One canonical song per slug; rewrites overwrite
within the slug.

**Consumer override:** if the consuming project's `CLAUDE.md` or rules define their own songwriting
artifact layout, that layout wins. The table above is the default, not a mandate.

## Template override

When loading any `templates/<name>.md`, check
`${CLAUDE_PROJECT_DIR}/songwriting/templates/pat-pattison/<name>.md` first. A project-level
override wins over the bundled skill default (first match), so writers layer custom versions without
forking the plugin.

## Output-to-file conventions

When the user asks for variations / multiple options, write each option to a `variations/<section>-<line>.md`
file as a labeled menu. Don't dump options inline. **"Inline dump" means the whole generated set
pasted into chat, unlabeled and untrimmed, not candidates in chat at all.** A trimmed menu of 3-4
candidates rendered as full-context section blocks is required in chat, per
[variations](variations.md) "Presenting the candidates: chat vs file"; the untrimmed set is what
goes to the file. When introducing a rhyme pair, run the
identity-vs-rhyme check (pre-vowel consonants must differ) per
[audit-checklist](audit-checklist.md) "Per-line checklist", rhyme stability, before declaring "this rhymes". Identity is not rhyme (per
[rhyme-fundamentals](rhyme-fundamentals.md)).
