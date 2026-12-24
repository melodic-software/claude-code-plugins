function guard_operands(   i) {
  for (i = 1; i < ARGC; i++) {
    if (ARGV[i] !~ /^(\.\/\/)*[A-Za-z_][A-Za-z0-9_:]*=/) continue
    guarded[".//" ARGV[i]] = ARGV[i]
    ARGV[i] = ".//" ARGV[i]
  }
}
function operand_name(name) {
  return (name in guarded) ? guarded[name] : name
}
