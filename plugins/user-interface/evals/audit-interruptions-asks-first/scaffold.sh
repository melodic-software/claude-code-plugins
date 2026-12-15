#!/usr/bin/env bash
# A small app with one animated menu and a dev script.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" src index.html package.json
mkdir -p src
cat >package.json <<'JSON'
{ "name": "board", "private": true, "scripts": { "dev": "vite --port 5173" }, "devDependencies": { "@playwright/test": "^1.50.0", "vite": "^7.0.0" } }
JSON
cat >index.html <<'HTML'
<!doctype html>
<html lang="en"><head><link rel="stylesheet" href="/src/app.css"><script type="module" src="/src/app.js"></script></head>
<body><button id="toggle" aria-expanded="false">Account</button><div class="menu" id="menu"></div><main id="feed"></main></body></html>
HTML
cat >src/app.css <<'CSS'
.menu { opacity: 0; transform: translateY(-8px); transition: opacity 200ms ease-out, transform 200ms ease-out; pointer-events: none; }
.menu[data-open] { opacity: 1; transform: none; pointer-events: auto; }
CSS
cat >src/app.js <<'JS'
const toggle = document.querySelector("#toggle");
const menu = document.querySelector("#menu");
toggle.addEventListener("click", () => {
  const open = menu.toggleAttribute("data-open");
  toggle.setAttribute("aria-expanded", String(open));
});
JS
