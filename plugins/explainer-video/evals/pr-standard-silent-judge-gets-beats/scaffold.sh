#!/usr/bin/env bash
# A finished silent delivery render with its storyboard, in a repository whose default branch sets
# verification: standard for the explainer-video plugin.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p video/render docs/conventions
printf '.work/\n' >.gitignore
printf 'verification: standard\n' >docs/conventions/explainer-video.yaml
cat >video/storyboard.json <<'JSON'
{
  "version": 1,
  "title": "Odd squares",
  "chapters": [{"id": "main", "title": "Squares"}],
  "moments": [
    {"id": "one", "chapter": "main", "template": "title", "data": {"subtitle": "One square"}, "narration": "", "covers": []},
    {"id": "four", "chapter": "main", "template": "diagram", "data": {"nodes": [{"label": "1 + 3 = 4"}]}, "narration": "", "covers": []}
  ]
}
JSON
printf '\n' >video/render/script.txt
ffmpeg -y -loglevel error -f lavfi -i color=c=black:s=854x480:d=6:r=30 -pix_fmt yuv420p video/render/video.mp4
ffmpeg -y -loglevel error -f lavfi -i color=c=black:s=854x480 -frames:v 1 \
  -vf "drawbox=x=300:y=100:w=80:h=80:color=white:t=fill" video/render/contact-sheet-01.png
cat >video/render/manifest.json <<'JSON'
{
  "video": {"path": "video.mp4", "duration_s": 6.0, "width": 3840, "height": 2160, "captions": "burned"},
  "captions_srt": "captions.srt",
  "chapters": [{"id": "main", "title": "Squares", "start_s": 0.0}],
  "contact_sheet": [{"path": "contact-sheet-01.png", "frames": 2}],
  "screenshots": [],
  "parts": [],
  "oversize": null,
  "defects": [],
  "status": "pass"
}
JSON

git add -A
git commit -q -m "feat: odd squares explainer"

mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
