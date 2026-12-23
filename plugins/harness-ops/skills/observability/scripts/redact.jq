# The one redaction rule for observability output. Shared by redact.sh and hook-transcript-timing.sh.
# Two token rules: 32 or more characters, `/` allowed, that mix upper case, lower case and digits, as a base64
# key does; then the same length without `/`, one a digit. The first runs first, so that a key with a long
# segment is replaced whole. Lowercase paths stay readable. A 40-hex
# string can be a token, so it is redacted too: print short commit SHAs and session ids.
def redact_credentials: gsub("(?<![A-Za-z0-9_-])(?<k>DATABASE_URL|CONNECTION_STRING|(AWS|GITHUB|GH)_[A-Za-z0-9_]*|([A-Za-z0-9_]*_)?(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH)|--?(?!(SORT|CACHE|PRIMARY|PARTITION|FOREIGN|IDEMPOTENCY|GROUP|HASH)-KEY=)([A-Za-z0-9]+[_-])*(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH))=(\"[^\"]*\"|\\x27[^\\x27]*\\x27|[^[:space:]\"\\x27]*)"; "\(.k)=[redacted]"; "i")
  | gsub("(?<s>[A-Za-z][A-Za-z0-9+.-]*://)[^/[:space:]@]+@"; "\(.s)[redacted]@");
def redact: tostring | gsub("[\\p{Cc}\\p{Cf}]"; "")
  | redact_credentials
  | gsub("(?=[A-Za-z+/_-]*[0-9])(?=[A-Z0-9+/_-]*[a-z])(?=[a-z0-9+/_-]*[A-Z])[A-Za-z0-9+/_-]{32,}={0,2}"; "[redacted-token]")
  | gsub("(?=[A-Za-z+_-]*[0-9])[A-Za-z0-9+_-]{32,}={0,2}"; "[redacted-token]");

# A mixed-case path with a digit matches the first token rule, so two hooks in one folder would read the
# same. A path that rule would hide keeps its file name, which is redacted by itself. The name must be one no
# slashed base64 key can end in (an extension, or lowercase words joined by `-` or `_`), or the program being
# run: the start of a command, or the word after an interpreter. The `sh` in `x.sh` is not an interpreter.
# Credentials are hidden before a path is shortened, because shortening can drop the `://` that marks URL
# userinfo. A URL, or a name holding `@`, is never shortened.
def hook_label:
  "[^[:space:]\"\\x27;&|()=/]" as $c | "(?<d>(?:\($c)*/)+)" as $dir | "(?![^[:space:]\"\\x27;&|)])" as $end
  | def shorten: if (.d | contains("://")) or (.f | contains("@")) then .d + .f
      elif .d + .f | redact | contains("[redacted-token]") then ".../\(.f)" else .d + .f end;
  tostring
  | redact_credentials
  | gsub("(?<p>(?<![A-Za-z0-9_.-])(?:bash|sh|zsh|dash|node|bun|python3?|pwsh|ruby|perl)[[:space:]]+[\"\\x27]?)\($dir)(?<f>\($c)+)\($end)"; .p + shorten)
  | gsub("(?<p>(?:^|[;&|(])[[:space:]]*[\"\\x27]?)\($dir)(?<f>\($c)+)\($end)"; .p + shorten)
  | gsub("(?<![^[:space:]\"\\x27;&|(])\($dir)(?<f>\($c)+\\.[A-Za-z0-9]{1,4}|[a-z][a-z0-9]*(?:[_-][a-z0-9]+)+)\($end)"; shorten)
  | redact;
