/**
 * What a Driver adapter throws: the driver's own error, classified. kind drives the
 * Session's outcome; message is the driver's text, which reaches the agent's tool result
 * but never stderr.
 *
 * kind:
 * - login: the server refused the sign-in (number holds the server error, such as 18456).
 * - tls: the TLS handshake or certificate check failed.
 * - unreachable: no connection (DNS, refused, reset before sign-in).
 * - timeout: the driver's own timer ended a connect attempt.
 * - cancel: a request ended by a cancel.
 * - server: the server answered a request with an error (number holds it).
 * - closed: the connection ended under a request.
 * - aborted: the caller aborted an open.
 * - config: a connection setting could not be applied (names the key, never its value).
 */
export class DriverError extends Error {
  /**
   * @param {string} message
   * @param {{ kind: string, number?: number, transient?: boolean, code?: string, closed?: Promise<void> }} details
   */
  constructor(message, { kind, number, transient = false, code, closed }) {
    super(message);
    this.name = 'DriverError';
    this.kind = kind;
    this.number = number;
    this.transient = transient;
    if (code !== undefined) this.code = code;
    if (closed !== undefined) this.closed = closed;
  }
}
