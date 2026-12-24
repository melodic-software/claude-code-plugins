BEGIN { insteps = 0; step = 100 }
in_scalar() { next }
!insteps && /^  steps:[[:blank:]]*$/ { insteps = 1; next }
!insteps { next }
/^[^[:blank:]#]/ { insteps = 0; next }
/^  - / { step++ }
step > 100 { step_facts("  ") }
