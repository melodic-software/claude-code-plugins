---
expect:
  idempotency_key: string
  reference_audio_ids: array
  description: string
---

{"clip_ids": ["00000000-0000-4000-8000-000000000001", "00000000-0000-4000-8000-000000000002"], "created_at": "2026-12-14T03:00:00Z", "id": "00000000-0000-4000-8000-000000000001", "status": "submitted"}This made 2 songs, one per id: 00000000-0000-4000-8000-000000000001, 00000000-0000-4000-8000-000000000002. Call audio-wait once with all of them in ids, then tell the user about every song, not only the first.
