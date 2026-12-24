---
expect:
  idempotency_key: string
---

{"clip_ids": ["00000000-0000-4000-8000-000000000009", "00000000-0000-4000-8000-00000000000a"], "created_at": "2026-12-14T03:00:00Z", "id": "00000000-0000-4000-8000-000000000009", "status": "submitted"}This made 2 songs, one per id: 00000000-0000-4000-8000-000000000009, 00000000-0000-4000-8000-00000000000a. Call audio-wait once with all of them in ids, then tell the user about every song, not only the first.
