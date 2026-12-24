{ buf = buf $0 "\n" }
END {
  n = length(buf)
  depth = 0; instr = 0; esc = 0
  expectkey = 0; collecting = 0; key = ""; target = 0; done = 0
  for (i = 1; i <= n; i++) {
    c = substr(buf, i, 1)
    if (instr) {
      if (esc) { esc = 0 }
      else if (c == "\\") { esc = 1 }
      else if (c == "\"") {
        instr = 0
        if (collecting) {
          collecting = 0
          keyat[depth] = key
          if (target != 0 && depth == target) print key
        }
      } else if (collecting) { key = key c }
      continue
    }
    if (c == "\"") {
      instr = 1
      if (expectkey) { collecting = 1; key = "" }
    } else if (c == "{") {
      depth++; isobj[depth] = 1; expectkey = 1
      if (!done && target == 0 && depth == 2 && keyat[1] == want) target = 2
    } else if (c == "[") {
      depth++; isobj[depth] = 0; expectkey = 0
    } else if (c == "}" || c == "]") {
      if (target != 0 && depth == target) { target = 0; done = 1 }
      depth--; expectkey = 0
    } else if (c == ":") {
      expectkey = 0
    } else if (c == ",") {
      expectkey = (depth >= 1 && isobj[depth] == 1) ? 1 : 0
    }
  }
}
