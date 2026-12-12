import { register } from 'node:module';

if (process.env.RESOLVE_LOG) register(new URL('./resolve-recorder-hooks.mjs', import.meta.url), { data: { log: process.env.RESOLVE_LOG } });
