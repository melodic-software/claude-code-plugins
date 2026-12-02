---
bump: patch
---

### Fixed

- `block-root-delete-target` judges a recursive delete or move operand written with `${NAME:?}`, `${NAME:?msg}`, `${NAME?}`, `${NAME:-word}`, `${NAME-word}`, `${NAME:=word}` or `${NAME=word}` the way it judges `$NAME`, because each expands to `$NAME` whenever `NAME` is set. So `rm -rf "${HOME:?}"` is refused as a root delete, `D=/elsewhere; rm -rf "${D:?}/docs"` is judged as a delete of `/elsewhere/docs`, and `"${X:?}/"`, `"${X:?}"/*` and an unquoted `${S:?}/x` are refused like `"$X/"`, `"$X"/*` and `${S}/x`. It also judges `${NAME:-word}`, `${NAME-word}`, `${NAME:=word}`, `${NAME=word}`, `${NAME:+word}` and `${NAME+word}` as `word`, so `rm -rf "${X:-/etc}/x"` is judged as a delete of `/etc/x`, and it judges `"$NAME"/x` as `"$NAME/x"`, so `D=/elsewhere; rm -rf "$D"/docs` is judged as a delete of `/elsewhere/docs`. These operands used to pass unchecked. The old reading still applies too, so no operand that was refused before is let through. The bare-variable refusal's Fix line now says only to write the path out literally.
