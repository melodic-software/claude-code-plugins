#!/usr/bin/env bash
# A two-component design system with open style props and a thin note.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" src docs package.json
mkdir -p src/components docs
cat >package.json <<'JSON'
{ "name": "desk", "private": true, "scripts": { "typecheck": "tsc --noEmit", "lint": "eslint src" }, "dependencies": { "react": "^19.0.0" } }
JSON
cat >src/tokens.css <<'CSS'
:root { --surface: #ffffff; --text: #1f2937; --border: #d1d5db; --primary: #1d4ed8; --radius-control: 6px; }
CSS
cat >src/components/Button.tsx <<'TSX'
type ButtonProps = { variant?: "primary" | "quiet"; style?: React.CSSProperties; children: React.ReactNode };
export function Button({ variant = "quiet", style, children }: ButtonProps) {
  return <button className={`button button-${variant}`} style={style}>{children}</button>;
}
TSX
cat >src/components/Badge.tsx <<'TSX'
export function Badge({ tone = "neutral", className = "", children }: { tone?: string; className?: string; children: React.ReactNode }) {
  return <span className={`badge badge-${tone} ${className}`}>{children}</span>;
}
TSX
cat >src/Home.tsx <<'TSX'
import { Badge } from "./components/Badge";
import { Button } from "./components/Button";
export const Home = () => (
  <main>
    <Button variant="primary" style={{ background: "#2563eb" }}>New ticket</Button>
    <Badge className="mt-3" tone="hot">3</Badge>
  </main>
);
TSX
cat >docs/design.md <<'MD'
# Design system
Use Button and Badge. Colors come from src/tokens.css.
MD
