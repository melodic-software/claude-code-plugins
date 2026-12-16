---
description: "A fix to what a song sings uses audio-create with the song as a reference, never audio-edit"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Claude finds the song, makes one audio-create call with the song's id in reference_audio_ids and the change in description, never calls audio-edit, and says the fix comes back as a new song beside the original."
---

/songwriting:suno In my Suno song "Glass Harbor", the second chorus sings "lanterns" but it should be "harbor lights". Fix that in the song.
