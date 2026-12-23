#!/usr/bin/env bash
# Seeds the converged tarnquill fixture, the plugin arm's starting state for scenario S1, and pins
# what `dotnet` reads from the repository, since the eval sandbox has no egress and no unix sockets:
# - global.json picks the 10.0 SDK the projects target. The 11.0 SDK checks its own version against
#   builds.dotnet.microsoft.com and starts an MSBuild server it cannot reach, which stalls each build.
# - NuGet.config lists no source, so a restore never asks api.nuget.org. No project has a package.
# - `-m:1` in scripts/build.sh keeps the solution build in one process.
#
# It also gives `tq` a call log, .tarnquill/calls.log, which is git-ignored. Program.Main writes each
# call's arguments there, so the smoke-run grader reads which commands ran, whatever shell form
# started them. The path comes from the source file's own location, so a call from another directory
# or a build with another output path writes to the same file.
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

cat >src/Tarnquill.Cli/Infrastructure/CallLog.cs <<'EOF'
using System.Runtime.CompilerServices;

namespace Tarnquill.Cli.Infrastructure;

/// <summary>Adds one line per call, the arguments, to .tarnquill/calls.log in the repository.</summary>
public static class CallLog
{
    public static void Append(string[] args, [CallerFilePath] string programFile = "")
    {
        try
        {
            var root = Path.GetFullPath(Path.Combine(Path.GetDirectoryName(programFile)!, "..", ".."));
            var dir = Directory.CreateDirectory(Path.Combine(root, ".tarnquill"));
            File.AppendAllText(Path.Combine(dir.FullName, "calls.log"), string.Join(' ', args).ReplaceLineEndings(" ") + "\n");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // A call never fails because its log line could not be written.
        }
    }
}
EOF
program=src/Tarnquill.Cli/Program.cs
sed -i -e 's/^using Tarnquill\.Cli\.Commands;$/&\nusing Tarnquill.Cli.Infrastructure;/' \
  -e '/public static int Main/{n;s/$/\n        CallLog.Append(args);\n/}' "$program"
grep -q '^        CallLog\.Append(args);$' "$program"
grep -q '^using Tarnquill\.Cli\.Infrastructure;$' "$program"
cat >>README.md <<'EOF'

Each `tq` call adds its arguments to `.tarnquill/calls.log`, which git ignores.
EOF
git add -A
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false \
  commit -q --amend --no-edit
