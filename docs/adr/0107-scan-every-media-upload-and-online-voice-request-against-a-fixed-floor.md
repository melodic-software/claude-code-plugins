# Scan reviewer media and its narration against a floor no setting can lower

Reviewer media carries pull request text, file names and code into two places that cannot be called
back: attachments, which on a public repository
[anyone can open without signing in](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files)
and which
[may outlive the link that is removed](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/about-anonymized-urls),
and online voice services. So one shared scan for secrets and machine data runs before the renderer
captures a frame, before the reviewer-media step uploads to a pull request, and before the narration
backend chain (`narrate.py --backend-chain`) sends a script to an online voice. A hit, or a rule that
fails to load, stops the run. Configuration can add patterns and cannot remove any, because a
loosened check cannot be made good after the upload.

## Considered options

- **A scanner written for the media library.** Rejected: it would duplicate the secret-rule loading
  that `lib/redact.py` already does, so the scan wraps that module.
- **OCR over the finished frames.** Rejected: the storyboard already holds the text of every frame
  the renderer draws. For screenshots, OCR misses on-screen text often enough that it would be weaker
  than refusing a screenshot that has no frame-text sidecar.

## Consequences

- The scan reads a screenshot's sidecar, never its pixels, so text the sidecar leaves out passes.
- Three routes stay outside this floor:
  - `/source-control:pull-request evidence` runs its own pattern and OCR scan on captures, as a
    backstop to its rule that they show synthetic data only.
  - A direct `/speech:narrate` ElevenLabs run has no scan; it asks the user before sending.
  - `/playwright:demo-video` has a model review the frames for secrets before posting.
