#!/usr/bin/env bash
# Seeds the converged tarnquill fixture, the plugin arm's starting state for scenario S1, and pins
# what `dotnet` reads from the repository, since the eval sandbox has no egress and no unix sockets:
# - global.json picks the 10.0 SDK the projects target. The 11.0 SDK checks its own version against
#   builds.dotnet.microsoft.com and starts an MSBuild server it cannot reach, which stalls each build.
# - NuGet.config lists no source, so a restore never asks api.nuget.org. No project has a package.
# - `-m:1` in scripts/build.sh keeps the solution build in one process.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/seed.sh" tarnquill converged

cat >global.json <<'EOF'
{
  "sdk": {
    "version": "10.0.100",
    "rollForward": "latestFeature"
  }
}
EOF
cat >NuGet.config <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
  </packageSources>
</configuration>
EOF
sed -i 's/Tarnquill\.sln" --nologo$/& -m:1/' scripts/build.sh
grep -q -- '--nologo -m:1$' scripts/build.sh
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false \
  commit -q --amend --no-edit
