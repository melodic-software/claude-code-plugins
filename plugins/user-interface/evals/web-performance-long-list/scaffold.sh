#!/usr/bin/env bash
# A React app with a virtualizer installed and unused, beside a list package that does not virtualize.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" package.json src
mkdir -p src
cat >package.json <<'JSON'
{
  "name": "loghouse",
  "private": true,
  "type": "module",
  "dependencies": {
    "@tanstack/react-query": "^5.59.0",
    "@tanstack/react-virtual": "^3.10.9",
    "react": "^19.0.0",
    "react-dom": "^19.0.0",
    "react-infinite-scroll-component": "^6.1.0"
  }
}
JSON
cat >src/LogList.jsx <<'JSX'
import { useEffect, useState } from 'react';

export function LogList() {
  const [rows, setRows] = useState([]);

  useEffect(() => {
    fetch('/api/logs?limit=5000').then((r) => r.json()).then(setRows);
  }, []);

  return (
    <div className="log-list" style={{ height: 480, overflow: 'auto' }}>
      {rows.map((row) => (
        <div key={row.id} className="log-row" style={{ height: 32 }}>
          {row.message}
        </div>
      ))}
    </div>
  );
}
JSX
