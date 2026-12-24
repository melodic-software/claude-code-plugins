function isAsciiWord(code) {
  return (
    (code >= 48 && code <= 57) ||
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    code === 95
  );
}

function startsWithAsciiIgnoreCase(text, lowerPrefix, pos) {
  if (pos + lowerPrefix.length > text.length) return false;
  for (let i = 0; i < lowerPrefix.length; i += 1) {
    let code = text.charCodeAt(pos + i);
    if (code >= 65 && code <= 90) code += 32;
    if (code !== lowerPrefix.charCodeAt(i)) return false;
  }
  return true;
}

function stripHtmlCommentsOnce(text) {
  const parts = [];
  let cursor = 0;
  while (cursor < text.length) {
    const start = text.indexOf("<!--", cursor);
    if (start === -1) {
      parts.push(text.slice(cursor));
      break;
    }
    if (start > cursor) parts.push(text.slice(cursor, start));
    const end = text.indexOf("-->", start + 4);
    if (end === -1) {
      parts.push(text.slice(start));
      break;
    }
    cursor = end + 3;
  }
  return parts.join("");
}

function findBlockClose(text, tagName, startPos) {
  const closePrefix = `</${tagName}`;
  let pos = text.indexOf("<", startPos);
  while (pos !== -1) {
    if (
      startsWithAsciiIgnoreCase(text, closePrefix, pos) &&
      !isAsciiWord(text.charCodeAt(pos + closePrefix.length))
    ) {
      const gt = text.indexOf(">", pos + closePrefix.length);
      if (gt !== -1) return gt + 1;
    }
    pos = text.indexOf("<", pos + 1);
  }
  return -1;
}

function stripTagBlockOnce(text, tagName) {
  const openPrefix = `<${tagName}`;
  const parts = [];
  let cursor = 0;
  while (cursor < text.length) {
    const lt = text.indexOf("<", cursor);
    if (lt === -1) {
      parts.push(text.slice(cursor));
      break;
    }
    if (lt > cursor) parts.push(text.slice(cursor, lt));
    if (
      startsWithAsciiIgnoreCase(text, openPrefix, lt) &&
      !isAsciiWord(text.charCodeAt(lt + openPrefix.length))
    ) {
      const openEnd = text.indexOf(">", lt + openPrefix.length);
      const closeEnd = openEnd === -1 ? -1 : findBlockClose(text, tagName, openEnd + 1);
      if (closeEnd !== -1) {
        cursor = closeEnd;
        continue;
      }
    }
    parts.push("<");
    cursor = lt + 1;
  }
  return parts.join("");
}

export function stripHtmlCommentsAndBlocks(text) {
  let cleaned = String(text);
  let prev;
  do {
    prev = cleaned;
    cleaned = stripHtmlCommentsOnce(cleaned);
    cleaned = stripTagBlockOnce(cleaned, "script");
    cleaned = stripTagBlockOnce(cleaned, "style");
  } while (cleaned !== prev);
  return cleaned;
}
