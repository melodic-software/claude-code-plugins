---
description: 'Legacy scene 2 (triggers-on-ambient-loop-with-audio). sc-audio-embed covers the WAV marker, seek and embed.py on a slash prompt; this case keeps the natural trigger and the WebM recording ask. Scaffold writes audio/rain.wav. Graders read the final HTML for the inlined WAV, WebAudio, the click start, the loop and the audio field, and the reply for the --record mux statement. Path refit: the prompt names the output folder and file. Needs --scaffold.'
tags: [pixel-art, scene, trigger, audio, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The scene skill fires; out/rain/rain.html inlines the WAV, uses WebAudio started on a click, loops, sets __pixelScene.audio, and the reply says how --record handles audio.'
---

animated pixel background, an ambient loop of rain on a city street, use `./audio/rain.wav` for sound, and record a WebM preview. Put everything in `out/rain/`, with the final file `out/rain/rain.html`.
