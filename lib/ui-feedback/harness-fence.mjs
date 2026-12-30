import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

import { canonicalOrigin } from "./dev-origin.mjs";

export function fenceHeaders(bridgeOrigin) {
  return { "Content-Security-Policy": `frame-ancestors ${canonicalOrigin(bridgeOrigin)}` };
}

export function harnessFence(bridgeOrigin) {
  const headers = Object.entries(fenceHeaders(bridgeOrigin));
  return (req, res, next) => {
    for (const [name, value] of headers) res.setHeader(name, value);
    next();
  };
}

function main(argv) {
  if (argv.length !== 1) {
    console.error("usage: node harness-fence.mjs <bridge origin>");
    process.exit(2);
  }
  try {
    for (const [name, value] of Object.entries(fenceHeaders(argv[0])))
      process.stdout.write(`${name}: ${value}\n`);
  } catch (err) {
    console.error(`harness-fence: ${err.message}`);
    process.exit(2);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href)
  main(process.argv.slice(2));
