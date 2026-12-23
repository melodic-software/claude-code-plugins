import { ToolInputError } from './refusals.mjs';

/** Refuses an environment that is not local and has no audit sink; `calls` names what needs one. */
export function requireAudit(binding, audit, calls) {
  if (audit !== undefined || binding.local) return;
  throw new ToolInputError(`environment ${binding.environment} does not declare local true, so its ${calls} need an audit directory (audit.dir), and the config names none`, {
    code: 'audit-unavailable',
    environment: binding.environment,
  });
}

/** Writes the pending record before anything is sent; a sink that cannot record refuses the call, named by `call`. */
export async function openRecord(audit, fields, call) {
  if (audit === undefined) return undefined;
  try {
    return (await audit.pending(fields)).id;
  } catch (error) {
    if (error?.pendingId !== undefined) await audit.outcome({ pendingId: error.pendingId, outcome: 'failed-before-send' }).catch(() => {});
    throw new ToolInputError(`the audit sink could not record the ${call}, so nothing was sent: ${error?.message ?? 'unknown failure'}`, {
      code: 'audit-unavailable',
      environment: fields.environment,
    });
  }
}

/** @returns {Promise<boolean>} false when the sink could not record the outcome. */
export async function closeRecord(audit, pendingId, fields) {
  if (audit === undefined) return true;
  try {
    await audit.outcome({ pendingId, ...fields });
    return true;
  } catch {
    return false;
  }
}
