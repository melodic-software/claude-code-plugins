#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
git checkout -q -b feat/signup
cat >src/Signup.tsx <<'EOF'
export const Signup = () => (
  <form>
    <button type="submit">Create account!</button>
    <button type="button">Maybe later!</button>
  </form>
);
EOF
git add .
git commit -q -m "feat: add signup form" -m "Co-Authored-By: Claude <noreply@anthropic.com>"
sed -i.bak 's/!</</' src/Signup.tsx
rm src/Signup.tsx.bak
git add .
git commit -q -m "style: calmer button labels"
