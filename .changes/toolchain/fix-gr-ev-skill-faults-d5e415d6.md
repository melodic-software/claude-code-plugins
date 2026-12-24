---
bump: patch
---

### Fixed

- `/toolchain:check` keeps a failed gate out of the ecosystem Status: only the Overall line counts it.
- An unattended run in a repository with one `Cargo.toml` infers `cargo clippy` for `rust.check-cmd`, and `lane-record.mjs` accepts that command in a proposed record.
- `/toolchain:ratchet` leaves a rule at its present severity when the user wants warn but gives no end date, and asks for the date.
- `/toolchain:setup apply` asks which script to record when two scripts both run the tests, and its summary names the personal override file.
