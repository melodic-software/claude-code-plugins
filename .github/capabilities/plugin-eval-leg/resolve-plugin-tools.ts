import process from "node:process";
import { pathToFileURL } from "node:url";

import { writeGithubOutputs } from "./shared.ts";

export interface PluginToolsEnv {
  readonly PLUGINS_LIST?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export interface RequiredPluginTools {
  readonly ffmpeg: boolean;
  readonly shfmt: boolean;
  readonly goimports: boolean;
  readonly typos: boolean;
}

const FFMPEG_PLUGINS = [
  "plugins/explainer-video",
  "plugins/knowledge",
  "plugins/playwright",
] as const;
const SHFMT_PLUGINS = [
  "plugins/guardrails",
  "plugins/repo-hygiene",
  "plugins/bash-format",
  "plugins/source-control",
] as const;

export function resolveRequiredPluginTools(
  pluginsList: string | undefined,
): RequiredPluginTools {
  const list = pluginsList ?? "";
  return {
    ffmpeg: FFMPEG_PLUGINS.some((plugin) => list.includes(plugin)),
    shfmt: SHFMT_PLUGINS.some((plugin) => list.includes(plugin)),
    goimports: list.includes("plugins/go-format"),
    typos: list.includes("plugins/spelling"),
  };
}

export function emitPluginToolOutputs(
  env: PluginToolsEnv = process.env,
): RequiredPluginTools {
  const tools = resolveRequiredPluginTools(env.PLUGINS_LIST);
  writeGithubOutputs(
    {
      ffmpeg: tools.ffmpeg ? "true" : "false",
      shfmt: tools.shfmt ? "true" : "false",
      goimports: tools.goimports ? "true" : "false",
      typos: tools.typos ? "true" : "false",
    },
    env.GITHUB_OUTPUT,
  );
  return tools;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  emitPluginToolOutputs();
}
