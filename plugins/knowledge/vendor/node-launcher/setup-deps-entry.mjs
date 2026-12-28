#!/usr/bin/env node
import { pluginUrl } from "./plugin-root.mjs";

const { runPackageSetup } = await import(pluginUrl("vendor/node-launcher/setup-deps.mjs").href);

process.exit(runPackageSetup({ packageDir: import.meta.dirname, argv: process.argv.slice(2) }));
