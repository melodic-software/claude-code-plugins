// Loaded with node --import: records every module specifier the process resolves, one per line, in the file RESOLVE_LOG names.
// The test runner also loads every file under test/; without the variable it registers nothing.
import { register } from 'node:module';

if (process.env.RESOLVE_LOG) register(new URL('./resolve-recorder-hooks.mjs', import.meta.url), { data: { log: process.env.RESOLVE_LOG } });
