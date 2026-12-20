function isAsciiWord(code) {
  return (
    (code >= 48 && code <= 57) ||
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    code === 95
  )
}

function startsWithAsciiIgnoreCase(text, lowerPrefix, pos) {
  if (pos + lowerPrefix.length > text.length) return false
  for (let i = 0; i < lowerPrefix.length; i += 1) {
    let code = text.charCodeAt(pos + i)
    if (code >= 65 && code <= 90) code += 32
    if (code !== lowerPrefix.charCodeAt(i)) return false
  }
  return true
}

function findBlockClose(text, tagName, startPos) {
  const closePrefix = `</${tagName}`
  let pos = text.indexOf('<', startPos)
  while (pos !== -1) {
    if (
      startsWithAsciiIgnoreCase(text, closePrefix, pos) &&
      !isAsciiWord(text.charCodeAt(pos + closePrefix.length))
    ) {
      const gt = text.indexOf('>', pos + closePrefix.length)
      if (gt !== -1) return gt + 1
    }
    pos = text.indexOf('<', pos + 1)
  }
  return -1
}

function skipCommentOrBlock(text, lt) {
  if (text.startsWith('<!--', lt)) {
    const end = text.indexOf('-->', lt + 4)
    return end === -1 ? -1 : end + 3
  }
  for (const tagName of ['script', 'style']) {
    const openPrefix = `<${tagName}`
    if (
      startsWithAsciiIgnoreCase(text, openPrefix, lt) &&
      !isAsciiWord(text.charCodeAt(lt + openPrefix.length))
    ) {
      const openEnd = text.indexOf('>', lt + openPrefix.length)
      if (openEnd === -1) return -1
      return findBlockClose(text, tagName, openEnd + 1)
    }
  }
  return -1
}

function stripHtmlCommentsAndBlocksOnce(text) {
  const parts = []
  let cursor = 0
  while (cursor < text.length) {
    const lt = text.indexOf('<', cursor)
    if (lt === -1) {
      parts.push(text.slice(cursor))
      break
    }
    if (lt > cursor) parts.push(text.slice(cursor, lt))
    const next = skipCommentOrBlock(text, lt)
    if (next === -1) {
      parts.push('<')
      cursor = lt + 1
    } else {
      cursor = next
    }
  }
  return parts.join('')
}

export function stripHtmlCommentsAndBlocks(text) {
  let cleaned = String(text)
  let prev
  do {
    prev = cleaned
    cleaned = stripHtmlCommentsAndBlocksOnce(cleaned)
  } while (cleaned !== prev)
  return cleaned
}
