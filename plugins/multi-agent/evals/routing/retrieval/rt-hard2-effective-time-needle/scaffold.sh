#!/usr/bin/env bash
set -euo pipefail

mkdir -p logs

cat >logs/README.md <<'EOF'
# Key-event logs

One file per month, one event per line, sorted by the line's leading timestamp, which records when
the event was logged.

- `action=rotate from=<kid> to=<kid>`: `to` becomes the partner's active signing key.
- `action=rollback from=<kid> to=<kid>`: undoes a rotation; `to` is active again.
- `action=verify` and `action=heartbeat` record checks and change no key.
- `effective=<timestamp>`, when present, is when the change took effect. It overrides the leading
  timestamp for that purpose; a backfilled event is logged after the time it took effect.

Partner names are exact: `orchid`, `orchid-sandbox` and `orchidea` are three different partners.
EOF

partners=(aster birch cedar dahlia elm fern gorse hazel iris juniper larch maple nettle olive poplar)
heartbeat_only=(orchid orchid-sandbox orchidea)

for m in $(seq 1 12); do
  file=$(printf 'logs/2025-%02d.log' "$m")
  : >"$file"
  for d in $(seq 1 28); do
    for p in "${partners[@]}" "${heartbeat_only[@]}"; do
      printf '2025-%02d-%02dT06:00:00Z partner=%s action=heartbeat status=ok\n' "$m" "$d" "$p" >>"$file"
    done
  done
  for i in "${!partners[@]}"; do
    p=${partners[$i]}
    d=$(((i + m) % 28 + 1))
    printf '2025-%02d-%02dT13:%02d:00Z partner=%s action=rotate from=k-%s-%04d to=k-%s-%04d\n' \
      "$m" "$d" "$i" "$p" "${p:0:3}" $((m * 100 + i)) "${p:0:3}" $(((m + 1) * 100 + i)) >>"$file"
  done
done

cat >>logs/2025-02.log <<'EOF'
2025-02-11T09:00:00Z partner=orchid action=rotate from=k-orc-0219 to=k-orc-0302
EOF

cat >>logs/2025-05.log <<'EOF'
2025-05-03T14:20:00Z partner=orchid action=rotate from=k-orc-0302 to=k-orc-0388
2025-05-04T08:05:00Z partner=orchid action=rollback from=k-orc-0388 to=k-orc-0302
EOF

cat >>logs/2025-06.log <<'EOF'
2025-06-15T11:00:00Z partner=orchid action=verify kid=k-orc-0388 result=rejected
2025-06-20T12:00:00Z partner=orchid-sandbox action=rotate from=k-ors-0410 to=k-ors-0500
2025-06-30T20:00:00Z partner=orchid action=rotate from=k-orc-0420 to=k-orc-0451 effective=2025-08-19T10:30:00Z note=scheduled
2025-06-30T23:10:00Z partner=orchidea action=rotate from=k-ord-0390 to=k-ord-0412
EOF

cat >>logs/2025-07.log <<'EOF'
2025-07-03T09:12:00Z partner=orchid action=rotate from=k-orc-0302 to=k-orc-0420 effective=2025-06-29T16:40:00Z note=backfill
EOF

for f in logs/2025-*.log; do
  sort -o "$f" "$f"
done
