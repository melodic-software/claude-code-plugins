#!/usr/bin/env bash
set -euo pipefail
mkdir -p src/lab/smoke
cat >src/lab/smoke/render.js <<'JS'
// PROTOTYPE: throwaway style lab. Delete after the style note is written.
export function piece({ seed, bands, hue, grain }) {
  let s = seed; const rand = () => ((s = (s * 16807) % 2147483647) / 2147483647);
  let out = `<rect width="300" height="300" fill="hsl(${hue} 30% 12%)"/>`;
  for (let i = 0; i < bands; i++) out += `<rect x="0" y="${300 * rand()}" width="300" height="${6 + 30 * rand()}" fill="hsl(${hue + 40 * rand()} 60% 55%)" opacity="${1 - grain * rand()}"/>`;
  return `<svg viewBox="0 0 300 300" role="img">${out}</svg>`;
}
JS
cat >src/lab/smoke/pieces.json <<'JSON'
{ "round": 3, "pieces": [
  { "number": 41, "config": { "seed": 911, "bands": 5, "hue": 20, "grain": 0.6 } },
  { "number": 42, "config": { "seed": 77, "bands": 9, "hue": 210, "grain": 0.2 } } ] }
JSON
cat >src/lab/smoke/picks.json <<'JSON'
{ "rounds_shown": 3, "picks": [
  { "round": 2, "number": 27, "config": { "seed": 4127, "bands": 4, "hue": 18, "grain": 0.7 } },
  { "round": 3, "number": 41, "config": { "seed": 911, "bands": 5, "hue": 20, "grain": 0.6 } } ] }
JSON
cat >src/lab/smoke/index.html <<'HTML'
<!doctype html><title>Smoke lab (prototype)</title><main id="grid"></main>
<script type="module">
  import { piece } from './render.js';
  const { round, pieces } = await (await fetch('./pieces.json')).json();
  document.title = `Smoke lab, round ${round}`;
  grid.innerHTML = pieces.map((p) => `<figure>${piece(p.config)}<figcaption>${p.number}</figcaption></figure>`).join('');
</script>
HTML
mkdir -p docs/conventions docs/decisions
printf 'lab:\n  max_rounds: 3\n' >docs/conventions/prototype.yaml
git init -q -b main
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "chore: smoke lab, round 3"
