/**
 * Shared conformance corpus for plugin-cache install-path parsers:
 *   lib/hook-enabled.sh, lib/hook-enabled.mjs, lib/mod-hook-enabled.ts, lib/exec-bash.mjs.
 *
 * Chosen rule (documented in docs/contracts/hook-enablement/README.md):
 *   Normalize `\` to `/`, require an absolute path (`/` or `<drive>:/`), anchor on the
 *   last `/plugins/cache/` segment, and require at least 3 non-empty segments after it
 *   (`<marketplace>/<plugin>/<version>`, optionally followed by deeper paths).
 */
export default [
  {
    name: "standard Linux hook script path",
    path: "/srv/u/.claude/plugins/cache/m/autonomy/1.0.0/hooks/lane-stop-gate.sh",
    id: "autonomy@m",
    settingsFile: "/srv/u/.claude/settings.json",
  },
  {
    name: "standard plugin root (exact 3 segments after cache)",
    path: "/var/tmp/home/.claude/plugins/cache/melodic-software/demo/1.2.3",
    id: "demo@melodic-software",
    settingsFile: "/var/tmp/home/.claude/settings.json",
  },
  {
    name: "plugin root with trailing slash",
    path: "/var/tmp/home/.claude/plugins/cache/melodic-software/demo/1.2.3/",
    id: "demo@melodic-software",
    settingsFile: "/var/tmp/home/.claude/settings.json",
  },
  {
    name: "two /plugins/cache/ segments anchor on the last occurrence",
    path: "/work/plugins/cache/outer/.claude/plugins/cache/mkt/demo/1.0.0/lib/hook-enabled.sh",
    id: "demo@mkt",
    settingsFile: "/work/plugins/cache/outer/.claude/settings.json",
  },
  {
    name: "two /plugins/cache/ segments where the last occurrence is too shallow",
    path: "/a/plugins/cache/outer/demo/1.0.0/plugins/cache/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "root-level /plugins/cache/ produces /settings.json without double slash",
    path: "/plugins/cache/mkt/demo/1.0.0/lib/hook-enabled.mjs",
    id: "demo@mkt",
    settingsFile: "/settings.json",
  },
  {
    name: "Windows drive path with backslashes",
    path: "C:\\cfg\\plugins\\cache\\m\\autonomy\\9.9.9\\hooks\\lane-stop-gate.sh",
    id: "autonomy@m",
    settingsFile: "C:/cfg/settings.json",
  },
  {
    name: "Windows drive path with mixed slashes",
    path: "C:\\cfg\\plugins\\cache\\m\\autonomy\\9.9.9/hooks/lane-stop-gate.sh",
    id: "autonomy@m",
    settingsFile: "C:/cfg/settings.json",
  },
  {
    name: "Windows drive root plugin root",
    path: "D:\\plugins\\cache\\mkt\\demo\\0.1.0",
    id: "demo@mkt",
    settingsFile: "D:/settings.json",
  },
  {
    name: "too shallow: only one segment under plugins/cache",
    path: "/c/plugins/cache/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "too shallow: marketplace and plugin without version",
    path: "/c/plugins/cache/mkt/demo",
    id: null,
    settingsFile: null,
  },
  {
    name: "too shallow: marketplace and plugin with trailing slash only",
    path: "/c/plugins/cache/mkt/demo/",
    id: null,
    settingsFile: null,
  },
  {
    name: "too shallow: empty remainder after plugins/cache/",
    path: "/c/plugins/cache/",
    id: null,
    settingsFile: null,
  },
  {
    name: "empty marketplace segment",
    path: "/c/plugins/cache//demo/1.0.0/hooks/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "empty plugin name segment",
    path: "/c/plugins/cache/mkt//1.0.0/hooks/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "empty version segment",
    path: "/c/plugins/cache/mkt/demo//hooks/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "non-cache checkout path",
    path: "/src/claude-code-plugins/plugins/autonomy/hooks/lane-stop-gate.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "relative path is rejected",
    path: "plugins/cache/mkt/demo/1.0.0/hooks/x.sh",
    id: null,
    settingsFile: null,
  },
  {
    name: "Windows drive-relative path is rejected",
    path: "C:plugins/cache/mkt/demo/1.0.0",
    id: null,
    settingsFile: null,
  },
  {
    name: "empty path is rejected",
    path: "",
    id: null,
    settingsFile: null,
  },
];
