# Write the shared media library in Python with ffmpeg by subprocess

Several plugins encode video, check it or scan its text, and each installs on its own. The shared
code therefore lives once in `lib/media-render` and is copied into each plugin that needs it. It is
written in Python and runs ffmpeg as a subprocess, because the encode code it replaced and the
speech plugin were already Python. Only explainer-video's still frames use its Playwright capture.
The other capture paths stay separate on purpose.

## Considered options

- **All Node.** Rejected: it meant rewriting working Python encode and quality-check code, and
  speech stays Python, so two languages would remain anyway.
- **Python plus one shared Node capture module.** Rejected: pixel-art would gain a Node dependency,
  and two capture stacks would still remain.
- **PyAV, encoding inside the Python process.** Rejected: its own documentation advises against it
  when the `ffmpeg` command does the job.
- **Move the animation and pixel-art capture onto the shared one.** Rejected: animation's released
  `playwright_core` option depends on its Node capture, and pixel-art captures with the standard
  library alone.

## Consequences

- Every plugin that carries a library file takes on Python and the library's minimum version, so
  changing the language later means rewriting it for all of them.
- demo-video keeps its Node capture, because it replays live apps from scripts written in Node.
- Library files import no plugin and name no voice provider, so any plugin can carry them.
