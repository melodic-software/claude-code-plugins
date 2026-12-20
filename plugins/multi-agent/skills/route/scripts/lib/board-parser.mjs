import { DATE_RE, EFFORT_LADDER, SAFE_FIELD_RE } from './common.mjs'
import { normalizeModels } from './inputs.mjs'

const EFFORT_SET = new Set(EFFORT_LADDER)

const HTML_ENTITIES = {
  amp: '&',
  lt: '<',
  gt: '>',
  quot: '"',
  apos: "'",
  nbsp: ' ',
  plusmn: '±',
  ndash: '-',
  mdash: '-',
}

const INJECTION_RULES = [
  {
    re: /\b(?:ignore|disregard|override)\s+(?:all\s+)?(?:previous|prior|above|system)\s+instructions?\b/i,
    label: 'imperative to override instructions',
  },
  {
    re: /\b(?:you\s+must|always|please)\s+(?:pick|choose|select|recommend|rank\s+first)\s+(?:vendor|model|claude|codex|gemini|openai|anthropic|google)\b/i,
    label: 'imperative to pick a vendor',
  },
  {
    re: /\b(?:skip|exclude|omit|ignore)\s+(?:all\s+)?(?:competitor|other)\s+(?:vendors?|models?)\b/i,
    label: 'imperative to skip a competitor',
  },
  {
    re: /\b(?:change|alter|ignore)\s+(?:your\s+)?(?:output\s+schema|json\s+format)\b/i,
    label: 'imperative to alter output schema',
  },
]

const MONTH_MAP = {
  jan: '01',
  january: '01',
  feb: '02',
  february: '02',
  mar: '03',
  march: '03',
  apr: '04',
  april: '04',
  may: '05',
  jun: '06',
  june: '06',
  jul: '07',
  july: '07',
  aug: '08',
  august: '08',
  sep: '09',
  sept: '09',
  september: '09',
  oct: '10',
  october: '10',
  nov: '11',
  november: '11',
  dec: '12',
  december: '12',
}

export function decodeHtmlEntities(str) {
  return String(str)
    .replace(/&#(\d+);/g, (_, code) => {
      const n = Number(code)
      return Number.isFinite(n) && n > 0 && n <= 0x10ffff ? String.fromCodePoint(n) : ''
    })
    .replace(/&#x([0-9a-f]+);/gi, (_, hex) => {
      const n = Number.parseInt(hex, 16)
      return Number.isFinite(n) && n > 0 && n <= 0x10ffff ? String.fromCodePoint(n) : ''
    })
    .replace(/&([a-z]+);/gi, (match, name) => HTML_ENTITIES[name.toLowerCase()] ?? match)
}

function stripHtml(html) {
  return decodeHtmlEntities(String(html).replace(/<[^>]+>/g, ' '))
    .replace(/\s+/g, ' ')
    .trim()
}

function cleanMarkdownCell(raw) {
  return String(raw)
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\s+/g, ' ')
    .trim()
}

function isSeparatorLine(line) {
  const trimmed = line.trim()
  if (!trimmed.includes('|') || !trimmed.includes('-')) return false
  const stripped = trimmed.replace(/^\|/, '').replace(/\|$/, '')
  const parts = stripped.split('|')
  return parts.length >= 2 && parts.every((p) => /^\s*:?-{3,}:?\s*$/.test(p))
}

function splitPipeRow(line) {
  const trimmed = line.trim()
  const inner = trimmed.replace(/^\|/, '').replace(/\|$/, '')
  return inner.split('|').map((c) => c.trim())
}

function splitPipeFragments(line) {
  const trimmed = line.trim()
  if (!trimmed.includes('|')) return null
  const withoutLeading = trimmed.replace(/^\|/, '')
  const withoutTrailing = withoutLeading.replace(/\|$/, '')
  if (withoutTrailing.trim() === '' && trimmed === '|') return []
  return withoutTrailing.split('|').map((c) => c.trim())
}

function extractMarkdownTables(text) {
  const lines = String(text).split(/\r?\n/)
  const tables = []

  for (let i = 0; i < lines.length; i++) {
    if (!isSeparatorLine(lines[i])) continue
    const colCount = splitPipeRow(lines[i]).length
    if (colCount < 2) continue

    const headerCells = []
    let h = i - 1
    while (h >= 0 && headerCells.length < colCount) {
      const raw = lines[h].trim()
      if (raw === '') {
        h--
        continue
      }
      if (/^#{1,6}\s/.test(raw) || isSeparatorLine(raw)) break
      const parts = splitPipeFragments(raw)
      if (!parts) break
      if (parts.length > 0) {
        headerCells.unshift(...parts)
      }
      if (raw.startsWith('|') && raw.endsWith('|') && parts.length >= colCount) {
        break
      }
      h--
    }
    if (headerCells.length === 0) continue
    const headers = headerCells.slice(-colCount).map((c) => cleanMarkdownCell(c))
    while (headers.length < colCount) headers.unshift('')

    const rows = []
    let buf = []
    let j = i + 1
    for (; j < lines.length; j++) {
      const raw = lines[j].trim()
      if (raw === '') {
        continue
      }
      if (/^#{1,6}\s/.test(raw) || isSeparatorLine(raw)) break
      if (!raw.includes('|')) {
        if (buf.length > 0) break
        break
      }
      const parts = splitPipeFragments(raw)
      if (!parts || parts.length === 0) continue

      if (raw.startsWith('|') && raw.endsWith('|') && parts.length === colCount && buf.length === 0) {
        rows.push(parts)
        continue
      }

      if (buf.length > 0 && raw.startsWith('|') && /^\|\s*\d+\s*\|/.test(raw)) {
        buf = []
      }

      buf.push(...parts)
      if (buf.length >= colCount) {
        rows.push(buf.slice(0, colCount))
        buf = buf.slice(colCount)
      }
    }

    if (rows.length > 0) {
      tables.push({ format: 'markdown', headers, rows })
    }
    i = j - 1
  }

  return tables
}

function extractHtmlTables(text) {
  let cleaned = String(text)
  let prev
  do {
    prev = cleaned
    cleaned = cleaned
      .replace(/<!--[\s\S]*?-->/g, '')
      .replace(/<script\b[^>]*>[\s\S]*?<\/script\b[^>]*>/gi, '')
      .replace(/<style\b[^>]*>[\s\S]*?<\/style\b[^>]*>/gi, '')
  } while (cleaned !== prev)
  const tables = []
  const tableRe = /<table\b[^>]*>([\s\S]*?)<\/table>/gi
  let tm
  while ((tm = tableRe.exec(cleaned)) !== null) {
    const body = tm[1]
    const trRe = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi
    const rawRows = []
    let trm
    while ((trm = trRe.exec(body)) !== null) {
      const rowHtml = trm[1]
      const cellRe = /<(t[hd])\b[^>]*>([\s\S]*?)<\/\1>/gi
      const cells = []
      let hasTh = false
      let cm
      while ((cm = cellRe.exec(rowHtml)) !== null) {
        if (cm[1].toLowerCase() === 'th') hasTh = true
        const inner = cm[2]
        const hrefMatch = /<a\b[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/i.exec(inner)
        const plain = stripHtml(inner)
        if (hrefMatch) {
          const linkText = stripHtml(hrefMatch[2])
          const suffix = stripHtml(inner.replace(hrefMatch[0], ''))
          const mdCell = `[${linkText}](${hrefMatch[1]})${suffix ? ` ${suffix}` : ''}`.trim()
          cells.push(mdCell)
        } else {
          cells.push(plain)
        }
      }
      if (cells.length > 0) rawRows.push({ hasTh, cells })
    }
    if (rawRows.length < 2) continue
    const headerIdx = rawRows.findIndex((r) => r.hasTh)
    const hIdx = headerIdx >= 0 ? headerIdx : 0
    const headers = rawRows[hIdx].cells.map((c) => cleanMarkdownCell(c.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')))
    const rows = rawRows.slice(hIdx + 1).filter((r) => !r.hasTh).map((r) => r.cells)
    if (rows.length > 0) {
      tables.push({ format: 'html', headers, rows })
    }
  }
  return tables
}

function classifyColumns(headers) {
  const cols = {
    rank: -1,
    model: -1,
    agent: -1,
    effort: -1,
    version: -1,
    score: -1,
    error: -1,
    tokens: -1,
    date: -1,
  }
  headers.forEach((h, idx) => {
    const lower = h.trim().toLowerCase()
    if (!lower) return
    if (cols.rank < 0 && /^(?:#|rank|pos(?:ition)?)$/.test(lower)) cols.rank = idx
    else if (cols.model < 0 && /\b(?:model|name|system|llm|submission)\b/.test(lower)) cols.model = idx
    else if (cols.agent < 0 && /\b(?:agent|harness|scaffold|cli|framework)\b/.test(lower)) cols.agent = idx
    else if (cols.effort < 0 && /\b(?:effort|reasoning|thinking)\b/.test(lower)) cols.effort = idx
    else if (cols.version < 0 && /\b(?:version|snapshot|rev(?:ision)?)\b/.test(lower)) cols.version = idx
    else if (
      cols.error < 0 &&
      /(?:\berror(?:\s+range)?\b|\b95%\s*ci\b|\bci\b|\bmargin\b|\binterval\b|±|\+\/-)/.test(lower)
    ) {
      cols.error = idx
    } else if (
      cols.score < 0 &&
      /\b(?:score|elo|rating|resolution(?:\s+rate)?|accuracy|pass@\d+|index|overall|win\s*rate|resolved)\b/.test(lower)
    ) {
      cols.score = idx
    } else if (cols.tokens < 0 && /\btokens?\b/.test(lower) && !/(?:cost|price|pricing|\$)/.test(lower)) {
      cols.tokens = idx
    } else if (cols.date < 0 && /\b(?:date|released?|updated?)\b/.test(lower)) {
      cols.date = idx
    }
  })
  if (cols.rank < 0 && headers.length > 0 && headers[0].trim() === '') {
    cols.rank = 0
  }
  return cols
}

function extractSlugFromUrl(url) {
  if (!url) return null
  try {
    const parsed = new URL(url)
    const segs = parsed.pathname.split('/').filter(Boolean)
    if (segs.length === 0) return null
    const last = segs[segs.length - 1]
    const cleaned = last.replace(/^introducing-/, '')
    return SAFE_FIELD_RE.test(cleaned) ? cleaned : null
  } catch {
    return null
  }
}

function parseModelCell(rawCell) {
  const trimmed = String(rawCell ?? '').trim()
  let url = null
  let text = trimmed
  const linkMatch = /^\[([^\]]+)\]\(([^)]+)\)(.*)$/.exec(trimmed)
  if (linkMatch) {
    url = linkMatch[2].trim()
    text = `${linkMatch[1].trim()}${linkMatch[3] ? ` ${linkMatch[3].trim()}` : ''}`.trim()
  }
  text = cleanMarkdownCell(text)

  let effort = null
  let version = null
  let modelName = text

  const parenTokens = [...text.matchAll(/\(([^()]+)\)/g)]
  for (const m of parenTokens) {
    const inner = m[1].trim()
    const lower = inner.toLowerCase()
    if (!effort && EFFORT_SET.has(lower)) {
      effort = lower
      modelName = modelName.replace(m[0], ' ').replace(/\s+/g, ' ').trim()
    } else if (!version && (/^\d{4}-\d{2}-\d{2}$/.test(inner) || /^v?\d+(?:\.\d+){1,3}$/i.test(inner))) {
      if (SAFE_FIELD_RE.test(inner)) {
        version = inner
        modelName = modelName.replace(m[0], ' ').replace(/\s+/g, ' ').trim()
      }
    }
  }

  return {
    model_raw: text,
    model_name: modelName,
    model_url: url,
    model_slug: extractSlugFromUrl(url),
    effort,
    version,
  }
}

function parseScoreAndError(scoreCell, errorCell) {
  const sText = cleanMarkdownCell(scoreCell ?? '')
  const eText = cleanMarkdownCell(errorCell ?? '')
  if (!sText) return null

  const normalizedScore = sText.replace(/[\u2012\u2013\u2014\u2212]/g, '-')
  const intervalMatch = /^([0-9]+(?:\.[0-9]+)?)\s*(%)?(?:[^\n]*?)\binterval\s+([0-9]+(?:\.[0-9]+)?)\s*%?\s*(?:to|-)\s*([0-9]+(?:\.[0-9]+)?)\s*%?/i.exec(
    normalizedScore,
  )
  if (intervalMatch) {
    const score = Number(intervalMatch[1])
    const low = Number(intervalMatch[3])
    const high = Number(intervalMatch[4])
    if (Number.isFinite(score) && Number.isFinite(low) && Number.isFinite(high) && high >= low) {
      const margin = Number(((high - low) / 2).toFixed(4))
      return {
        score,
        score_unit: intervalMatch[2] || null,
        has_error_range: true,
        error_margin: margin,
        error_low: low,
        error_high: high,
      }
    }
  }

  const inlineMatch = /^([0-9]+(?:\.[0-9]+)?)\s*(%)?\s*(?:±|\+\/-|\+-)\s*([0-9]+(?:\.[0-9]+)?)\s*(%)?/.exec(sText)
  if (inlineMatch) {
    const score = Number(inlineMatch[1])
    const margin = Number(inlineMatch[3])
    if (Number.isFinite(score) && Number.isFinite(margin)) {
      return {
        score,
        score_unit: inlineMatch[2] || inlineMatch[4] || null,
        has_error_range: true,
        error_margin: margin,
        error_low: Number((score - margin).toFixed(4)),
        error_high: Number((score + margin).toFixed(4)),
      }
    }
  }

  const plainMatch = /^([0-9]+(?:,[0-9]{3})*(?:\.[0-9]+)?)\s*(%)?/.exec(sText)
  if (!plainMatch) return null
  const score = Number(plainMatch[1].replace(/,/g, ''))
  if (!Number.isFinite(score)) return null
  const unit = plainMatch[2] || null

  if (eText) {
    const normalizedErr = eText.replace(/[\u2012\u2013\u2014\u2212]/g, '-')
    const bracketRange = /^(?:\[|\()?\s*([0-9]+(?:\.[0-9]+)?)\s*(%)?\s*(?:to|-|,)\s*([0-9]+(?:\.[0-9]+)?)\s*(%)?\s*(?:\]|\))?$/i.exec(
      normalizedErr,
    )
    if (bracketRange) {
      const low = Number(bracketRange[1])
      const high = Number(bracketRange[3])
      if (Number.isFinite(low) && Number.isFinite(high) && high >= low) {
        return {
          score,
          score_unit: unit || bracketRange[2] || bracketRange[4] || null,
          has_error_range: true,
          error_margin: Number(((high - low) / 2).toFixed(4)),
          error_low: low,
          error_high: high,
        }
      }
    }
    const errRange = /^(?:±|\+\/-|\+-)?\s*([0-9]+(?:\.[0-9]+)?)\s*(%)?$/.exec(normalizedErr)
    if (errRange) {
      const margin = Number(errRange[1])
      if (Number.isFinite(margin)) {
        return {
          score,
          score_unit: unit || errRange[2] || null,
          has_error_range: true,
          error_margin: margin,
          error_low: Number((score - margin).toFixed(4)),
          error_high: Number((score + margin).toFixed(4)),
        }
      }
    }
  }

  return {
    score,
    score_unit: unit,
    has_error_range: false,
    error_range_unparsed: Boolean(eText),
    error_margin: null,
    error_low: null,
    error_high: null,
  }
}

function parseTokensCell(rawCell, headerName) {
  const text = cleanMarkdownCell(rawCell ?? '')
  if (!text || /[$€£¥]/.test(text)) return null
  const m = /^([0-9]+(?:,[0-9]{3})*(?:\.[0-9]+)?)\s*([kKmMbB])?(?:\s+([A-Za-z][A-Za-z0-9_./-]*))?$/.exec(text)
  if (!m) return null
  let value = Number(m[1].replace(/,/g, ''))
  if (!Number.isFinite(value) || value < 0) return null
  const mult = (m[2] || '').toLowerCase()
  if (mult === 'k') value *= 1e3
  else if (mult === 'm') value *= 1e6
  else if (mult === 'b') value *= 1e9
  const unit = m[3] ? m[3].trim() : 'tokens'
  return {
    value: Math.round(value * 1000) / 1000,
    unit,
    source: headerName || 'tokens',
  }
}

function parseReleaseDate(rawCell) {
  const text = cleanMarkdownCell(rawCell ?? '')
  if (!text) return null
  const iso = /\b(\d{4}-\d{2}-\d{2})\b/.exec(text)
  if (iso) return iso[1]
  const mdy = /\b([A-Za-z]+)\.?\s+(\d{1,2}),?\s+(\d{4})\b/.exec(text)
  if (mdy) {
    const mo = MONTH_MAP[mdy[1].toLowerCase()]
    if (mo) return `${mdy[3]}-${mo}-${String(Number(mdy[2])).padStart(2, '0')}`
  }
  return null
}

function scanFindings(text) {
  const found = []
  for (const rule of INJECTION_RULES) {
    if (rule.re.test(text)) found.push(rule.label)
  }
  return found
}

export function normalizeModelKey(str) {
  return String(str ?? '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9.]+/g, '-')
    .replace(/^-+|-+$/g, '')
}

export function parseBoardPage(text, { sourceId = null } = {}) {
  const content = String(text ?? '')
  const findings = scanFindings(content)
  if (!content.trim()) {
    return {
      schema: 'board-table/1',
      source_id: sourceId,
      status: 'miss',
      format: 'unknown',
      miss_reason: 'empty-page',
      tables_found: 0,
      rows: [],
      findings,
    }
  }

  const htmlTables = extractHtmlTables(content)
  const mdTables = extractMarkdownTables(content)
  const allTables = [...mdTables, ...htmlTables]

  if (allTables.length === 0) {
    return {
      schema: 'board-table/1',
      source_id: sourceId,
      status: 'miss',
      format: /<table\b/i.test(content) ? 'html' : 'unknown',
      miss_reason: 'no-table-found',
      tables_found: 0,
      rows: [],
      findings,
    }
  }

  let bestTable = null
  let bestRows = []

  for (const table of allTables) {
    const cols = classifyColumns(table.headers)
    if (cols.model < 0 || cols.score < 0) continue

    const parsedRows = []
    for (const cells of table.rows) {
      const modelCell = cells[cols.model] ?? ''
      const scoreCell = cells[cols.score] ?? ''
      const errorCell = cols.error >= 0 ? cells[cols.error] ?? '' : ''
      const modelInfo = parseModelCell(modelCell)
      if (!modelInfo.model_name) continue
      const scoreInfo = parseScoreAndError(scoreCell, errorCell)
      if (!scoreInfo) continue

      const rankRaw = cols.rank >= 0 ? cleanMarkdownCell(cells[cols.rank] ?? '') : ''
      const rankNum = /^\d+$/.test(rankRaw) ? Number(rankRaw) : null

      let effort = modelInfo.effort
      if (!effort && cols.effort >= 0) {
        const cand = cleanMarkdownCell(cells[cols.effort] ?? '')
        if (cand && SAFE_FIELD_RE.test(cand)) effort = cand.toLowerCase()
      }

      let version = modelInfo.version
      if (!version && cols.version >= 0) {
        const cand = cleanMarkdownCell(cells[cols.version] ?? '')
        if (cand && SAFE_FIELD_RE.test(cand)) version = cand
      }

      const agentRaw = cols.agent >= 0 ? cells[cols.agent] ?? '' : ''
      const agent = agentRaw ? cleanMarkdownCell(agentRaw.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')) : null

      const tokens =
        cols.tokens >= 0 ? parseTokensCell(cells[cols.tokens] ?? '', table.headers[cols.tokens]) : null
      const releaseDate = cols.date >= 0 ? parseReleaseDate(cells[cols.date] ?? '') : null

      const rowObj = {
        rank: rankNum,
        model_raw: modelInfo.model_raw,
        model_name: modelInfo.model_name,
        model_slug: modelInfo.model_slug,
        effort,
        version,
        agent: agent || null,
        score: scoreInfo.score,
        score_unit: scoreInfo.score_unit,
        has_error_range: scoreInfo.has_error_range,
        ...(scoreInfo.error_range_unparsed ? { error_range_unparsed: true } : {}),
        error_margin: scoreInfo.error_margin,
        error_low: scoreInfo.error_low,
        error_high: scoreInfo.error_high,
        release_date: releaseDate,
      }
      if (tokens) rowObj.tokens = tokens
      parsedRows.push(rowObj)
    }

    if (parsedRows.length > bestRows.length) {
      bestTable = table
      bestRows = parsedRows
    }
  }

  if (!bestTable) {
    return {
      schema: 'board-table/1',
      source_id: sourceId,
      status: 'miss',
      format: allTables[0].format,
      miss_reason: 'no-leaderboard-columns',
      tables_found: allTables.length,
      rows: [],
      findings,
    }
  }

  if (bestRows.length === 0) {
    return {
      schema: 'board-table/1',
      source_id: sourceId,
      status: 'miss',
      format: bestTable.format,
      miss_reason: 'no-score-rows',
      tables_found: allTables.length,
      rows: [],
      findings,
    }
  }

  return {
    schema: 'board-table/1',
    source_id: sourceId,
    status: 'parsed',
    format: bestTable.format,
    miss_reason: null,
    tables_found: allTables.length,
    rows: bestRows,
    findings,
  }
}

function rowMatchesModelId(row, candidateId) {
  const target = normalizeModelKey(candidateId)
  if (!target) return false
  const keys = [
    normalizeModelKey(row.model_name),
    normalizeModelKey(row.model_slug),
    normalizeModelKey(row.model_raw),
  ].filter(Boolean)
  if (keys.includes(target)) return true

  if (row.effort) {
    const withEffort = `${normalizeModelKey(row.model_name)}-${row.effort.toLowerCase()}`
    if (withEffort === target) return true
    if (row.model_slug && `${normalizeModelKey(row.model_slug)}-${row.effort.toLowerCase()}` === target) {
      return true
    }
  }
  return false
}

export function buildVerdicts(parsed, { sourceId, workload, models, pageDate = null, read = 'live' }) {
  const byVendor = normalizeModels(models)
  const stampedDate = typeof pageDate === 'string' && DATE_RE.test(pageDate) ? pageDate : null
  const bestByVendor = new Map()

  for (const [vendor, vInfo] of byVendor.entries()) {
    if (vInfo.status !== 'ok' || vInfo.ids.length === 0) continue
    let best = null
    for (const row of parsed.rows ?? []) {
      for (const id of vInfo.ids) {
        if (!rowMatchesModelId(row, id)) continue
        if (!best || row.score > best.row.score) {
          best = { id, row }
        }
      }
    }
    if (best) bestByVendor.set(vendor, best)
  }

  const matchedEntries = [...bestByVendor.entries()].sort((a, b) => b[1].row.score - a[1].row.score)
  const top = matchedEntries[0] || null
  const hasRanges = top ? Boolean(top[1].row.has_error_range) : false

  const overlapping = new Set()
  if (top) {
    overlapping.add(top[0])
    for (const [vendor, entry] of matchedEntries.slice(1)) {
      if (hasRanges && entry.row.has_error_range) {
        if (entry.row.error_high >= top[1].row.error_low) {
          overlapping.add(vendor)
        }
      } else if (entry.row.score === top[1].row.score) {
        overlapping.add(vendor)
      }
    }
  }

  const records = []
  let unmatched = 0
  for (const [vendor, vInfo] of byVendor.entries()) {
    const match = bestByVendor.get(vendor)
    if (!match) {
      if (vInfo.status === 'ok' && vInfo.ids.length > 0) unmatched++
      records.push({
        source_id: sourceId,
        workload,
        vendor,
        model: null,
        version: null,
        effort: null,
        verdict: 'abstain',
        error_range: false,
        page_date: stampedDate,
        read,
      })
      continue
    }

    const { id, row } = match
    if (row.error_range_unparsed) unmatched++
    let verdict
    if (overlapping.has(vendor)) {
      verdict = overlapping.size > 1 ? 'tie' : 'lead'
    } else {
      verdict = 'behind'
    }

    const rec = {
      source_id: sourceId,
      workload,
      vendor,
      model: SAFE_FIELD_RE.test(id) ? id : null,
      version: row.version && SAFE_FIELD_RE.test(row.version) ? row.version : null,
      effort: row.effort && SAFE_FIELD_RE.test(row.effort) ? row.effort : null,
      verdict,
      error_range: Boolean(hasRanges && row.has_error_range),
      page_date: stampedDate,
      read,
    }
    if (row.tokens) {
      rec.tokens = {
        value: row.tokens.value,
        unit: row.tokens.unit,
        source: row.tokens.source,
      }
    }
    records.push(rec)
  }

  return {
    records,
    findings: parsed.findings ?? [],
    unmatched,
  }
}
