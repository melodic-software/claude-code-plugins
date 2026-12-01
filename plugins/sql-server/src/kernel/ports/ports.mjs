/**
 * The ports the kernel and the feature slices call. Only main.mjs picks the
 * adapter behind each one, from adapters/<port>/<kind>.mjs.
 *
 * @typedef {object} Driver
 * @property {() => Promise<{ Connection: Function, Request: Function, TYPES: object }>} load
 *   The tedious-shaped driver, loaded on the first call.
 *
 * @typedef {object} SecretProvider
 * @property {(name: string) => string} read The named secret's value; throws, naming the secret and never a value, when it is not set.
 *
 * @typedef {object} IdentityProvider
 * @property {(auth: object) => Promise<object>} authentication The driver's authentication block for one config auth entry.
 *
 * @typedef {object} Clock
 * @property {(callback: () => void, ms: number) => unknown} setTimeout
 * @property {(handle: unknown) => void} clearTimeout
 *
 * @typedef {object} ConfigSource
 * @property {() => object} read The raw config, before parsing.
 *
 * @typedef {object} AuditSink
 * @property {(event: object) => void} record
 *
 * @typedef {object} StatsSink
 * @property {(metric: object) => void} record
 */

export const PORTS = Object.freeze({
  driver: Object.freeze(['load']),
  secret: Object.freeze(['read']),
  identity: Object.freeze(['authentication']),
  clock: Object.freeze(['setTimeout', 'clearTimeout']),
  config: Object.freeze(['read']),
  audit: Object.freeze(['record']),
  stats: Object.freeze(['record']),
});
