# Shared media library (`lib/media-render`)

Shared Python media encoding, verification, captioning, loudness, contact-sheet, and scanning helpers bundled into plugins during `dist` assembly ([ADR 0156](../../docs/adr/0156-assemble-plugins-on-dist-branch-via-git-subdir.md)).

## Design notes

- **Python with `ffmpeg` by subprocess.** Python matches the encoding code this library replaced and the `speech` plugin, avoiding a second language rewrite. Calling the `ffmpeg` CLI as a subprocess was chosen over PyAV because PyAV's own documentation advises against PyAV when the `ffmpeg` CLI suffices.
- **Capture paths stay split by plugin.** Only `explainer-video`'s still frames use `media_capture.py` (Playwright for Python). `animation` keeps its Node capture because its released `playwright_core` `userConfig` option depends on it, `pixel-art` captures with the Python standard library alone (no Node or Playwright dependency), and `demo-video` replays live apps from Node scripts.
- **Library purity.** Files in `lib/media-render` must import no plugin and name no voice provider so any plugin can bundle them independently.
