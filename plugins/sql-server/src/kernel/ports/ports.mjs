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
 * @property {(ref: object, options?: { key?: string, label?: string, signal?: AbortSignal, cacheKey?: string }) => Promise<string>} resolve
 *   The value a secret reference names; rejects naming the reference (label) and never a value. key keys any
 *   memo or single flight the provider keeps; cacheKey names any stored copy, key when unset.
 * @property {(ref: object) => object} describe What the reference is, for setup; never a value or an argv element.
 *
 * @typedef {object} IdentityProvider
 * @property {(environment: string, principal: object, options?: { role?: 'read' | 'write', signal?: AbortSignal, server?: string, port?: number }) => Promise<object>} authFor
 *   The driver's authentication block for one config auth entry of one environment.
 * @property {(principal: object) => string} principalKey The login an auth entry signs in as, comparable across entries.
 *
 * @typedef {object} Clock
 * @property {(callback: () => void, ms: number) => unknown} setTimeout
 * @property {(handle: unknown) => void} clearTimeout
 * @property {() => number} now Wall-clock milliseconds since the epoch.
 * @property {() => number} monotonic Milliseconds from an arbitrary origin that never goes back; budgets use it.
 *
 * @typedef {object} ConfigStat
 * @property {number} mtimeMs
 * @property {number} ctimeMs
 * @property {number} size
 *
 * @typedef {object} ConfigSource
 * @property {string} path How messages name the config.
 * @property {() => Uint8Array} read The config's bytes as stored, before any decoding; throws a ConfigError naming why it cannot.
 * @property {() => ConfigStat} stat The config's change markers; throws when it cannot be read.
 * @property {(onChange: () => void) => () => void} watch Calls onChange, at most debounced, after the config may have
 *   changed; returns a stop function. A missed event is caught by the stat on the next call.
 * @property {(bytes: Uint8Array) => void} replace Writes the whole config at once: a temporary file in the same directory,
 *   then a rename over the config.
 *
 * @typedef {object} AuditSink
 * @property {(record: object) => Promise<{ id: string }>} pending Resolves once the record is durable, before a
 *   statement is sent; rejects with AuditUnavailableError (kernel/ports/audit-record.mjs) when it cannot record.
 * @property {(record: object) => Promise<void>} outcome Closes a pending record; rejects with AuditUnavailableError.
 * @property {(record: object) => Promise<{ file: string, rowCount: number }>} [beforeImage]
 *   Writes and fsyncs the redacted before-image for an UPDATE, DELETE or MERGE before COMMIT; rejects with AuditUnavailableError.
 * @property {() => Promise<{ removed: number }>} [pruneBeforeImages]
 *   Removes before-image files older than the configured retention window.
 * @property {(record: { environment: string, flag: 'keepText' | 'scripts.keepText', configFingerprint: string }) => Promise<void>} [textDropped]
 *   Records that a config change in force turned an environment's audit text flag off; rejects with AuditUnavailableError.
 * @property {() => Promise<{ records: { environment: string, id: string, time: string }[], corruptLines: number }>} [unresolved]
 *   Pending records no outcome closes, across every writer of the sink.
 *
 * @typedef {object} StatsSink
 * @property {(metric: object) => void} record Best effort: never throws and never makes a call wait.
 */

export const PORTS = Object.freeze({
  driver: Object.freeze(['open']),
  secret: Object.freeze(['resolve', 'describe']),
  identity: Object.freeze(['authFor', 'principalKey']),
  clock: Object.freeze(['setTimeout', 'clearTimeout', 'now', 'monotonic']),
  config: Object.freeze(['read', 'stat', 'watch', 'replace']),
  audit: Object.freeze(['pending', 'outcome']),
  stats: Object.freeze(['record']),
});

/** The methods every connection a Driver opens carries. */
export const DRIVER_CONNECTION = Object.freeze(['runBatch', 'cancel', 'reset', 'close', 'broken']);
