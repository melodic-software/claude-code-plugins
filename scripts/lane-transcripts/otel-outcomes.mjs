import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { gunzipSync } from "node:zlib";

const OTEL_ARTIFACT_PREFIX = "automation-otel-";
const MAX_TELEMETRY_PLAIN = 64 * 1024 * 1024;
const SAFE_JSON_ENTRY = /^(?!.*\.\.)[A-Za-z0-9._/-]+\.jsonl?$/;
const FALLBACK_REASONS = new Set(["credit-stop", "auth", "no-key", "limit-stop", "api-keys-disabled"]);
const OUTCOME_ALIASES = new Map([
  ["success", "success"],
  ["passed", "success"],
  ["ok", "success"],
  ["failure", "failure"],
  ["failed", "failure"],
  ["error", "error"],
  ["timeout", "timeout"],
  ["timed_out", "timeout"],
  ["timed-out", "timeout"],
  ["skip", "skip"],
  ["skipped", "skip"],
  ["cancellation", "cancellation"],
  ["cancelled", "cancellation"],
  ["canceled", "cancellation"],
]);
const SECRET_PATTERN = /^(?:(?:([A-Z][A-Z0-9_]{0,75})_)?CLAUDE_CODE_OAUTH_TOKEN|([A-Z][A-Z0-9_]{0,84})_CLAUDE_API_KEY)$/;
const TRACEPARENT_PATTERN = /^[0-9a-f]{2}-([0-9a-f]{32})-([0-9a-f]{16})-[0-9a-f]{2}$/i;
const ARTIFACT_ATTEMPT_PATTERN = /-(\d+)$/;

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

function parseTraceparent(value) {
  if (typeof value !== "string") return {};
  const match = TRACEPARENT_PATTERN.exec(value.trim());
  return match ? { traceId: match[1].toLowerCase(), spanId: match[2].toLowerCase() } : {};
}

function toSafeInt(value) {
  if (typeof value === "number" && Number.isSafeInteger(value)) return value;
  if (typeof value === "string" && /^\d+$/.test(value.trim())) {
    const parsed = Number(value.trim());
    if (Number.isSafeInteger(parsed)) return parsed;
  }
  return undefined;
}

function toFiniteNonNeg(value) {
  if (typeof value === "number" && Number.isFinite(value) && value >= 0) return value;
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Number(value.trim());
    if (Number.isFinite(parsed) && parsed >= 0) return parsed;
  }
  return undefined;
}

function toBool(value) {
  if (typeof value === "boolean") return value;
  if (value === "true") return true;
  if (value === "false") return false;
  return undefined;
}

function normalizeOutcome(raw) {
  return typeof raw === "string" ? OUTCOME_ALIASES.get(raw.trim().toLowerCase()) : undefined;
}

function normalizeCredential(raw) {
  const secretRaw = isObject(raw) ? raw.secret : raw;
  if (typeof secretRaw !== "string") return undefined;
  const secret = secretRaw.trim();
  const match = SECRET_PATTERN.exec(secret);
  if (!match) return undefined;
  const [, tokenRole, keyRole] = match;
  const role = keyRole ?? tokenRole;
  const kind = keyRole ? "api-key" : "oauth-token";
  return role ? { secret, kind, role } : { secret, kind };
}

function otlpAttrValue(attr) {
  const val = attr?.value;
  if (!isObject(val)) return undefined;
  if (typeof val.stringValue === "string") return val.stringValue;
  if (typeof val.intValue === "number" || typeof val.intValue === "string") return toSafeInt(val.intValue);
  if (typeof val.doubleValue === "number") return val.doubleValue;
  return typeof val.boolValue === "boolean" ? val.boolValue : undefined;
}

function normalizeCallCounter(raw) {
  if (!isObject(raw)) return undefined;
  const requests = toSafeInt(raw.requests);
  if (requests === undefined || requests < 0) return undefined;
  const graphql = toSafeInt(raw.graphql) ?? 0;
  const notModified = toSafeInt(raw.notModified ?? raw.not_modified) ?? 0;
  return graphql >= 0 && notModified >= 0 ? { requests, graphql, notModified } : undefined;
}

function parseGithubCallsObject(raw) {
  let obj = raw;
  if (typeof raw === "string") {
    try {
      obj = JSON.parse(raw);
    } catch {
      return undefined;
    }
  }
  if (!isObject(obj)) return undefined;
  const githubToken = normalizeCallCounter(obj.githubToken ?? obj.github_token ?? obj["github-token"]);
  const lanesApp = normalizeCallCounter(obj.lanesApp ?? obj.lanes_app ?? obj["lanes-app"]);
  if (!githubToken && !lanesApp) return undefined;
  return { ...(githubToken ? { githubToken } : {}), ...(lanesApp ? { lanesApp } : {}) };
}

function readTokenCounterFromAttrs(attrs, snake, camel) {
  const requests = toSafeInt(attrs[`automation.github_calls.${snake}.requests`] ?? attrs[`automation.github_calls.${camel}.requests`]);
  if (requests === undefined) return undefined;
  const graphql = toSafeInt(attrs[`automation.github_calls.${snake}.graphql`] ?? attrs[`automation.github_calls.${camel}.graphql`]) ?? 0;
  const notModified = toSafeInt(attrs[`automation.github_calls.${snake}.not_modified`] ?? attrs[`automation.github_calls.${camel}.notModified`]) ?? 0;
  return normalizeCallCounter({ requests, graphql, notModified });
}

function githubCallsFromAttrs(attrs) {
  if (!isObject(attrs)) return undefined;
  const direct = parseGithubCallsObject(attrs["automation.github_calls"]);
  if (direct) return direct;
  const githubToken = readTokenCounterFromAttrs(attrs, "github_token", "githubToken");
  const lanesApp = readTokenCounterFromAttrs(attrs, "lanes_app", "lanesApp");
  if (!githubToken && !lanesApp) return undefined;
  return { ...(githubToken ? { githubToken } : {}), ...(lanesApp ? { lanesApp } : {}) };
}

function parseSingleJson(trimmed) {
  try {
    const parsed = JSON.parse(trimmed);
    if (Array.isArray(parsed)) return parsed.filter(isObject);
    if (isObject(parsed)) return [parsed];
  } catch {
    return null;
  }
  return null;
}

function parseJsonObjects(text) {
  const trimmed = text.trim();
  if (!trimmed) return [];
  const single = parseSingleJson(trimmed);
  if (single !== null) return single;
  const items = [];
  for (const rawLine of trimmed.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    try {
      const parsed = JSON.parse(line);
      if (isObject(parsed)) items.push(parsed);
    } catch {
      return [];
    }
  }
  return items;
}

function looksLikeOtelDocument(item) {
  return (
    Array.isArray(item.resourceSpans) ||
    (typeof item.eventType === "string" && isObject(item.runRef)) ||
    item.kind === "lane-outcome" ||
    (item.v === 1 && typeof item.lane === "string" && typeof item.outcome === "string")
  );
}

function readZipJsonTexts(bytes, tmpDir, deps) {
  const dir = mkdtempSync(path.join(tmpDir, "otel-"));
  try {
    const file = path.join(dir, "artifact.zip");
    writeFileSync(file, bytes, { mode: 0o600 });
    const entries = deps
      .unzip(["-Z1", file])
      .toString("utf8")
      .split(/\r?\n/)
      .map((name) => name.trim())
      .filter((name) => SAFE_JSON_ENTRY.test(name));
    const texts = [];
    let totalBytes = 0;
    for (const entry of entries) {
      const chunk = deps.unzip(["-p", file, entry]);
      totalBytes += chunk.length;
      if (totalBytes > MAX_TELEMETRY_PLAIN) return [];
      texts.push(chunk.toString("utf8"));
    }
    return texts;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function decodeDirectDocuments(bytes) {
  let plain = bytes;
  if (bytes.length >= 2 && bytes[0] === 0x1f && bytes[1] === 0x8b) {
    try {
      plain = gunzipSync(bytes, { maxOutputLength: MAX_TELEMETRY_PLAIN });
    } catch {
      return null;
    }
  }
  const direct = parseJsonObjects(plain.toString("utf8"));
  return direct.length > 0 && direct.some(looksLikeOtelDocument) ? direct : null;
}

function decodeArtifactDocuments(bytes, tmpDir, deps) {
  if (!Buffer.isBuffer(bytes) || bytes.length === 0 || bytes.length > MAX_TELEMETRY_PLAIN) return [];
  const isZipMagic = bytes.length >= 2 && bytes[0] === 0x50 && bytes[1] === 0x4b;
  if (!isZipMagic) {
    const direct = decodeDirectDocuments(bytes);
    if (direct !== null) return direct;
  }
  try {
    return readZipJsonTexts(bytes, tmpDir, deps).flatMap(parseJsonObjects);
  } catch {
    return [];
  }
}

function spanAttributesOf(span) {
  const attrs = {};
  for (const attr of span.attributes ?? []) {
    if (typeof attr?.key !== "string") continue;
    const value = otlpAttrValue(attr);
    if (value !== undefined) attrs[attr.key] = value;
  }
  return attrs;
}

function spanDurationOf(span, attrs) {
  const fromAttr = toSafeInt(attrs["automation.duration_ms"]);
  if (fromAttr !== undefined) return fromAttr;
  if (!span.startTimeUnixNano || !span.endTimeUnixNano) return undefined;
  const diff = Number(BigInt(span.endTimeUnixNano) - BigInt(span.startTimeUnixNano));
  return Number.isFinite(diff) && diff >= 0 ? Math.round(diff / 1e6) : undefined;
}

function extractSpanEntry(span) {
  if (!isObject(span) || typeof span.spanId !== "string") return null;
  const attrs = spanAttributesOf(span);
  return {
    traceId: typeof span.traceId === "string" ? span.traceId : undefined,
    spanId: span.spanId,
    parentSpanId: typeof span.parentSpanId === "string" && span.parentSpanId ? span.parentSpanId : undefined,
    durationMs: spanDurationOf(span, attrs),
    attrs,
  };
}

function collectSpans(documents) {
  const spans = new Map();
  const rawSpans = documents.flatMap((doc) =>
    (doc.resourceSpans ?? []).flatMap((rs) => (rs?.scopeSpans ?? []).flatMap((ss) => ss?.spans ?? [])),
  );
  for (const span of rawSpans) {
    const entry = extractSpanEntry(span);
    if (entry) spans.set(entry.spanId, entry);
  }
  return spans;
}

function deriveJobId(stage, legId, explicitJobId) {
  if (typeof explicitJobId === "string" && explicitJobId.trim()) return explicitJobId.trim();
  if (typeof legId !== "string" || !legId.trim()) return undefined;
  const cleanLeg = legId.trim();
  if (!stage || stage === "agent-leg" || stage === "evals" || cleanLeg.startsWith(`${stage}-`)) return cleanLeg;
  return `${stage}-${cleanLeg}`;
}

function normalizeUsage(raw) {
  if (!isObject(raw)) return undefined;
  const fields = {
    input: toSafeInt(raw.input ?? raw.input_tokens),
    output: toSafeInt(raw.output ?? raw.output_tokens),
    cacheRead: toSafeInt(raw.cacheRead ?? raw.cache_read_input_tokens),
    cacheCreation: toSafeInt(raw.cacheCreation ?? raw.cache_creation_input_tokens),
  };
  const kept = Object.fromEntries(Object.entries(fields).filter(([, value]) => value !== undefined && value >= 0));
  return Object.keys(kept).length > 0 ? kept : undefined;
}

function assignStructuredMeta(candidate, meta) {
  const handoff = toBool(meta.handoff);
  if (handoff !== undefined) candidate.handoff = handoff;
  const shellFailed = toBool(meta.shellFailed ?? meta.shell_failed);
  if (shellFailed !== undefined) candidate.shellFailed = shellFailed;
  const fallbackReason = isObject(meta.fallback) ? meta.fallback.reason : (meta.fallbackReason ?? meta.fallback_reason);
  if (typeof fallbackReason === "string" && FALLBACK_REASONS.has(fallbackReason)) {
    candidate.fallback = { reason: fallbackReason };
  }
  if (isObject(meta.resets)) candidate.resets = meta.resets;
  if (isObject(meta.error)) candidate.error = meta.error;
  if (isObject(meta.windows)) candidate.windows = meta.windows;
  if (Array.isArray(meta.models)) candidate.models = meta.models;
}

function assignNumericMeta(candidate, meta, span) {
  const turns = toSafeInt(meta.turns);
  if (turns !== undefined) candidate.turns = turns;
  const maxTurns = toSafeInt(meta.maxTurns ?? meta.max_turns);
  if (maxTurns !== undefined) candidate.maxTurns = maxTurns;
  const durationMs = toSafeInt(meta.durationMs ?? meta.duration_ms) ?? span?.durationMs;
  if (durationMs !== undefined) candidate.durationMs = durationMs;
  const costUsd = toFiniteNonNeg(meta.costUsd ?? meta.cost_usd);
  if (costUsd !== undefined) candidate.costUsd = costUsd;
  const usage = normalizeUsage(meta.usage);
  if (usage) candidate.usage = usage;
  const githubCalls =
    parseGithubCallsObject(meta.githubCalls ?? meta.github_calls ?? meta.githubCallsJson) ??
    githubCallsFromAttrs(span?.attrs);
  if (githubCalls) candidate.githubCalls = githubCalls;
}

function assignNonEmptyString(target, key, value) {
  if (typeof value === "string" && value) target[key] = value;
}

function buildLaneCandidate(fields) {
  const { lane, outcome, credential, meta, span, runId, runAttempt, traceId, spanId, parentSpanId, stage, legId, createdAt } = fields;
  if (!credential || !outcome || typeof lane !== "string") return null;
  const candidate = { v: 1, lane, outcome, credential };
  assignNonEmptyString(candidate, "activity", meta.activity);
  const failureClass = meta.class ?? meta.failureClass ?? span?.attrs?.["automation.failure_class"];
  if (outcome !== "success") assignNonEmptyString(candidate, "class", failureClass);
  const safeRunId = toSafeInt(runId);
  const safeAttempt = toSafeInt(runAttempt);
  if (safeRunId !== undefined) candidate.runId = safeRunId;
  if (safeAttempt !== undefined) candidate.runAttempt = safeAttempt;
  assignNonEmptyString(candidate, "traceId", traceId);
  assignNonEmptyString(candidate, "spanId", spanId);
  assignNonEmptyString(candidate, "parentSpanId", parentSpanId);
  assignNonEmptyString(candidate, "jobId", deriveJobId(stage, legId, meta.jobId));
  assignStructuredMeta(candidate, meta);
  assignNumericMeta(candidate, meta, span);
  return { candidate, createdAt: typeof createdAt === "string" ? createdAt : null, spanId };
}

function candidateFromLifecycleEvent(event, span) {
  const meta = isObject(event.dispatchMetadata) ? event.dispatchMetadata : {};
  const tp = parseTraceparent(event.traceparent);
  return buildLaneCandidate({
    lane: meta.lane ?? event.stage ?? event.pipelineName,
    outcome: normalizeOutcome(event.outcome ?? meta.outcome),
    credential: normalizeCredential(meta.credential ?? span?.attrs?.["automation.credential_ref"]),
    meta,
    span,
    runId: event.runRef?.runId ?? event.runRef?.id ?? meta.runId,
    runAttempt: event.runRef?.runAttempt ?? event.runRef?.attempt ?? meta.runAttempt,
    traceId: event.traceId ?? tp.traceId ?? span?.traceId,
    spanId: event.spanId ?? tp.spanId ?? span?.spanId,
    parentSpanId: meta.parentSpanId ?? span?.parentSpanId,
    stage: event.stage,
    legId: meta.legId,
    createdAt: event.timestamp,
  });
}

function candidateFromDirectRecord(doc, span) {
  return buildLaneCandidate({
    lane: doc.lane ?? doc.stage,
    outcome: normalizeOutcome(doc.outcome),
    credential: normalizeCredential(doc.credential ?? span?.attrs?.["automation.credential_ref"]),
    meta: doc,
    span,
    runId: doc.runId,
    runAttempt: doc.runAttempt,
    traceId: doc.traceId ?? span?.traceId,
    spanId: doc.spanId ?? span?.spanId,
    parentSpanId: doc.parentSpanId ?? span?.parentSpanId,
    stage: doc.stage,
    legId: doc.legId,
    createdAt: doc.timestamp,
  });
}

function isDirectLaneRecord(doc) {
  return doc.kind === "lane-outcome" || (doc.v === 1 && typeof doc.lane === "string" && typeof doc.outcome === "string");
}

function isLifecycleEvent(doc) {
  return typeof doc.eventType === "string" && isObject(doc.runRef);
}

function hasClaudeCredentialHint(doc, span) {
  if (doc.kind === "lane-outcome") return true;
  const meta = isObject(doc.dispatchMetadata) ? doc.dispatchMetadata : doc;
  const raw = meta.credential ?? span?.attrs?.["automation.credential_ref"];
  return Boolean(normalizeCredential(raw));
}

function docAttemptHint(doc) {
  const meta = isObject(doc.dispatchMetadata) ? doc.dispatchMetadata : doc;
  return toSafeInt(doc.runRef?.runAttempt ?? doc.runRef?.attempt ?? meta.runAttempt);
}

function recordIfValid(built, doc, span, state) {
  if (built) {
    const validated = state.validRecord(built.candidate);
    if (validated) {
      if (built.spanId) state.seenSpanIds.add(built.spanId);
      state.extracted.push({ record: validated, createdAt: built.createdAt });
      return;
    }
  }
  if (hasClaudeCredentialHint(doc, span)) {
    state.hadRejected = true;
    const attempt = docAttemptHint(doc);
    if (attempt !== undefined) state.rejectedAttempts.add(attempt);
    else state.rejectedUnknownAttempt = true;
  }
}

function ingestLifecycleEvent(doc, spans, state) {
  if (typeof doc.eventId === "string") {
    if (state.seenEventIds.has(doc.eventId)) return;
    state.seenEventIds.add(doc.eventId);
  }
  const spanId = typeof doc.spanId === "string" ? doc.spanId : parseTraceparent(doc.traceparent).spanId;
  if (spanId && state.seenSpanIds.has(spanId)) return;
  const span = spanId ? spans.get(spanId) : undefined;
  recordIfValid(candidateFromLifecycleEvent(doc, span), doc, span, state);
}

function extractOtelArtifactRecords({ bytes, tmpDir, deps, validRecord }) {
  const documents = decodeArtifactDocuments(bytes, tmpDir, deps);
  if (documents.length === 0) {
    return { records: [], undecodable: Buffer.isBuffer(bytes) && bytes.length > 0, hadRejected: false, rejectedAttempts: new Set(), rejectedUnknownAttempt: false };
  }
  const spans = collectSpans(documents);
  const state = {
    validRecord,
    seenEventIds: new Set(),
    seenSpanIds: new Set(),
    extracted: [],
    hadRejected: false,
    rejectedAttempts: new Set(),
    rejectedUnknownAttempt: false,
  };
  for (const doc of documents.filter(isDirectLaneRecord)) {
    const span = typeof doc.spanId === "string" ? spans.get(doc.spanId) : undefined;
    recordIfValid(candidateFromDirectRecord(doc, span), doc, span, state);
  }
  for (const doc of documents.filter(isLifecycleEvent)) ingestLifecycleEvent(doc, spans, state);
  return {
    records: state.extracted,
    undecodable: false,
    hadRejected: state.hadRejected,
    rejectedAttempts: state.rejectedAttempts,
    rejectedUnknownAttempt: state.rejectedUnknownAttempt,
  };
}

function artifactAttemptFromName(name) {
  const match = typeof name === "string" ? ARTIFACT_ATTEMPT_PATTERN.exec(name) : null;
  return match ? toSafeInt(match[1]) : undefined;
}

function createOtelCoverage() {
  return {
    coveredKeys: new Set(),
    legsByAttempt: new Map(),
    uncleanAttempts: new Set(),
    uncleanAll: false,
  };
}

function markOtelUnclean(coverage, attempt) {
  if (Number.isSafeInteger(attempt)) coverage.uncleanAttempts.add(attempt);
  else coverage.uncleanAll = true;
}

function registerOtelRecord(coverage, attempt, record) {
  if (!Number.isSafeInteger(attempt) || !isObject(record)) return;
  const secret = record.credential?.secret;
  if (record.spanId) coverage.coveredKeys.add(`span:${attempt}:${record.spanId}`);
  if (record.jobId) {
    coverage.coveredKeys.add(`job:${attempt}:${record.jobId}`);
    if (secret) coverage.coveredKeys.add(`jobcred:${attempt}:${record.jobId}:${secret}`);
  }
  if (record.lane) {
    coverage.coveredKeys.add(`lane:${attempt}:${record.lane}`);
    if (secret) coverage.coveredKeys.add(`lanecred:${attempt}:${record.lane}:${secret}`);
  }
  const legKey = record.jobId ?? record.lane ?? record.spanId;
  if (legKey) {
    if (!coverage.legsByAttempt.has(attempt)) coverage.legsByAttempt.set(attempt, new Set());
    coverage.legsByAttempt.get(attempt).add(legKey);
  }
}

function recordArtifactExtractionIssues(coverage, artifact, result) {
  if (result.undecodable) markOtelUnclean(coverage, artifactAttemptFromName(artifact.name));
  if (!result.hadRejected) return;
  if (result.rejectedUnknownAttempt || result.rejectedAttempts.size === 0) {
    markOtelUnclean(coverage, artifactAttemptFromName(artifact.name));
    return;
  }
  for (const attempt of result.rejectedAttempts) markOtelUnclean(coverage, attempt);
}

function collectOtelArtifactRows({ run, artifact, extracted, io, tally }) {
  const rows = [];
  const defaultAttempt = Number.isSafeInteger(run.run_attempt) ? run.run_attempt : 1;
  for (const { record, createdAt } of extracted) {
    const attempt = record.runAttempt ?? defaultAttempt;
    const traceId = io.traceIdOf(run.id, attempt);
    if (!io.recordMatchesRunAttempt(record, run.id, attempt, traceId)) {
      tally.mismatched++;
      continue;
    }
    const stamp = createdAt ?? artifact.created_at ?? run.updated_at ?? run.created_at;
    rows.push({
      run_id: run.id,
      run_attempt: attempt,
      trace_id: traceId,
      check_run_id: artifact.id,
      job_name: artifact.name,
      lane: io.laneOf(run.path),
      workflow: typeof run.name === "string" ? run.name : null,
      created_at: stamp,
      date: stamp.slice(0, 10),
      record,
    });
  }
  return rows;
}

function ingestOtelArtifact({ artifact, run, known, knownRecords, coverage, tally, io }) {
  if (!Number.isSafeInteger(artifact.id)) return;
  if (artifact.expired || artifact.size_in_bytes > MAX_TELEMETRY_PLAIN) {
    markOtelUnclean(coverage, artifactAttemptFromName(artifact.name));
    return;
  }
  if (known.has(artifact.id)) {
    tally.known_artifacts++;
    for (const held of knownRecords.get(artifact.id) ?? []) registerOtelRecord(coverage, held.run_attempt, held.record);
    return;
  }
  const bytes = io.downloadArtifact(artifact.id);
  tally.artifacts++;
  const result = extractOtelArtifactRecords({ bytes, tmpDir: io.tmpDir, deps: io.deps, validRecord: io.validRecord });
  recordArtifactExtractionIssues(coverage, artifact, result);
  const rows = collectOtelArtifactRows({ run, artifact, extracted: result.records, io, tally });
  for (const row of rows) {
    io.appendOutcome({ ...row, job_records: rows.length });
    known.add(artifact.id);
    if (!knownRecords.has(artifact.id)) knownRecords.set(artifact.id, []);
    knownRecords.get(artifact.id).push(row);
    registerOtelRecord(coverage, row.run_attempt, row.record);
    tally.records++;
  }
}

export function copyRunOtelOutcomes({ run, known, knownRecords, tally, io }) {
  const coverage = createOtelCoverage();
  const artifacts = io.listArtifacts(run.id);
  const otelArtifacts = artifacts.filter((artifact) => typeof artifact?.name === "string" && artifact.name.startsWith(OTEL_ARTIFACT_PREFIX));
  if (otelArtifacts.length === 0) return coverage;
  io.ensureTmpDir();
  for (const artifact of otelArtifacts) ingestOtelArtifact({ artifact, run, known, knownRecords, coverage, tally, io });
  return coverage;
}

export function isRecordCoveredByOtel(coverage, attempt, record) {
  if (record.spanId && coverage.coveredKeys.has(`span:${attempt}:${record.spanId}`)) return true;
  const secret = record.credential?.secret;
  if (record.jobId) {
    return secret
      ? coverage.coveredKeys.has(`jobcred:${attempt}:${record.jobId}:${secret}`)
      : coverage.coveredKeys.has(`job:${attempt}:${record.jobId}`);
  }
  if (record.lane) {
    return secret
      ? coverage.coveredKeys.has(`lanecred:${attempt}:${record.lane}:${secret}`)
      : coverage.coveredKeys.has(`lane:${attempt}:${record.lane}`);
  }
  return false;
}

export function isAttemptFullyCoveredByOtel(coverage, attempt, laneJobCount) {
  if (coverage.uncleanAll || coverage.uncleanAttempts.has(attempt)) return false;
  if (laneJobCount <= 0) return false;
  return (coverage.legsByAttempt.get(attempt)?.size ?? 0) >= laneJobCount;
}
