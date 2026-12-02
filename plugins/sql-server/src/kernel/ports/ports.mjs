/**
 * The ports the kernel and the feature slices call. Only main.mjs picks the
 * adapter behind each one, from adapters/<port>/<kind>.mjs.
 *
 * @typedef {object} TlsSettings
 * @property {'strict' | 'mandatory' | 'optional'} encrypt
 * @property {boolean} trustServerCertificate
 * @property {string} [hostNameInCertificate]
 * @property {string} [caFile] An absolute path, read at each open.
 *
 * @typedef {object} DriverTarget
 * @property {string} server The host, without an instance name.
 * @property {number} [port]
 * @property {string} [instanceName] Present only when port is not.
 * @property {string} database
 * @property {string} appName
 * @property {object} authentication The identity provider's authentication block.
 * @property {TlsSettings} tls
 * @property {number} connectTimeoutMs This attempt's connect timeout.
 *
 * @typedef {object} BatchOptions
 * @property {boolean} [statement] Sent as a parameterized statement (sp_executesql) rather than a plain batch.
 * @property {Record<string, string | undefined>} [params] Named nvarchar parameters of a statement.
 * @property {(columns: string[]) => void} [onColumns]
 * @property {(values: unknown[]) => void} [onRow]
 *
 * @typedef {object} DriverConnection
 * @property {(sql: string, options?: BatchOptions) => Promise<void>} runBatch One round trip.
 * @property {() => void} cancel Asks the server to stop the running request; returns at once.
 * @property {() => Promise<void>} reset Resets the session state; one round trip.
 * @property {() => Promise<void>} close Resolves once the driver reports the connection ended, or its close deadline passes.
 * @property {() => boolean} broken Whether the driver reported an error or an end since open.
 *
 * @typedef {object} Driver
 * @property {(target: DriverTarget, options?: { signal?: AbortSignal }) => Promise<DriverConnection>} open
 *   Opens and signs in one connection; an abort closes the half-open connection.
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
 * @property {() => number} now Wall-clock milliseconds since the epoch.
 * @property {() => number} monotonic Milliseconds from an arbitrary origin that never goes back; budgets use it.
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
  driver: Object.freeze(['open']),
  secret: Object.freeze(['read']),
  identity: Object.freeze(['authentication']),
  clock: Object.freeze(['setTimeout', 'clearTimeout', 'now', 'monotonic']),
  config: Object.freeze(['read']),
  audit: Object.freeze(['record']),
  stats: Object.freeze(['record']),
});

/** The methods every connection a Driver opens carries. */
export const DRIVER_CONNECTION = Object.freeze(['runBatch', 'cancel', 'reset', 'close', 'broken']);
