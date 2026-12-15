#!/usr/bin/env bash
set -euo pipefail
mkdir -p src/components
cat >package.json <<'JSON'
{ "name": "annual-report", "private": true, "type": "module",
  "scripts": { "dev": "vite" },
  "dependencies": { "react": "^18.3.1", "react-dom": "^18.3.1" },
  "devDependencies": { "vite": "^5.4.0", "@vitejs/plugin-react": "^4.3.0" } }
JSON
cat >vite.config.js <<'JS'
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
export default defineConfig({ plugins: [react()] });
JS
cat >src/main.jsx <<'JS'
import React from 'react';
import { createRoot } from 'react-dom/client';
import App from './App.jsx';
createRoot(document.getElementById('root')).render(<App />);
JS
mkdir -p src/config src/lib docs/decisions
cat >src/config/torn-edge.json <<'JSON'
{ "seed": 4127, "depth": 18, "jaggedness": 0.73, "fiberDensity": 42 }
JSON
cat >src/lib/tornEdge.js <<'JS'
/** An SVG path for a torn paper edge, drawn from a saved configuration. */
export function tornEdgePath({ seed, depth, jaggedness, fiberDensity }, width = 1200) {
  let s = seed; const rand = () => ((s = (s * 16807) % 2147483647) / 2147483647);
  const pts = [];
  for (let x = 0; x <= width; x += 1200 / fiberDensity) pts.push([x, depth * (1 - jaggedness * rand())]);
  return 'M0 0 ' + pts.map(([x, y]) => `L${x.toFixed(1)} ${y.toFixed(1)}`).join(' ') + ` L${width} 0 Z`;
}
JS
cat >src/components/ReportCover.jsx <<'JS'
import edge from '../config/torn-edge.json';
import { tornEdgePath } from '../lib/tornEdge.js';
export default function ReportCover() {
  return (<div className="cover"><img src="/hero.jpg" alt="" />
    <svg viewBox="0 0 1200 40"><path d={tornEdgePath(edge)} /></svg></div>);
}
JS
cat >src/components/ReportFooter.jsx <<'JS'
export default function ReportFooter() {
  return (<footer className="footer">Annual report 2026</footer>);
}
JS
cat >src/App.jsx <<'JS'
import ReportCover from './components/ReportCover.jsx';
import ReportFooter from './components/ReportFooter.jsx';
export default function App() {
  return (<><ReportCover /><ReportFooter /></>);
}
JS
cat >docs/decisions/torn-edge.md <<'MD'
# Torn edge

The cover's torn edge was tuned in a throwaway generator at `/lab/torn-edge` and harvested into
`src/config/torn-edge.json` and `src/lib/tornEdge.js`. The generator was deleted.
not pushed: no secrets check in this repository
MD
cat >src/config/torn-edge.json.generator-family <<'YAML'
# Family record for /prototype:build-generator; production does not import this file.
restore_count: 1
YAML
git init -q -b main
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "feat: torn edge on the report cover"
