import path from "node:path";
import { pathToFileURL } from "node:url";

// https://nodejs.org/api/esm.html#no-node_path
const dataModules = process.env.CLAUDE_PLUGIN_DATA
  ? pathToFileURL(path.join(process.env.CLAUDE_PLUGIN_DATA, "node_modules", "__resolve-anchor__.js")).href
  : null;

function isBareSpecifier(specifier) {
  return (
    !specifier.startsWith(".") &&
    !specifier.startsWith("/") &&
    !specifier.startsWith("node:") &&
    !specifier.startsWith("file:")
  );
}

export async function resolve(specifier, context, next) {
  try {
    return await next(specifier, context);
  } catch (error) {
    if (
      dataModules &&
      error?.code === "ERR_MODULE_NOT_FOUND" &&
      isBareSpecifier(specifier)
    ) {
      return next(specifier, { ...context, parentURL: dataModules });
    }
    throw error;
  }
}
