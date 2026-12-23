# The one redaction rule for observability output. Shared by redact.sh and hook-transcript-timing.sh.
# The token rule needs a digit and leaves out `/`, so paths and names stay readable; a 40-hex string can be
# a token, so it is redacted too: print short commit SHAs.
def redact: tostring | gsub("[\\p{Cc}\\p{Cf}]"; "")
  | gsub("(?<![A-Za-z0-9_-])(?<k>DATABASE_URL|CONNECTION_STRING|(AWS|GITHUB|GH)_[A-Za-z0-9_]*|([A-Za-z0-9_]*_)?(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH)|--?(?!(SORT|CACHE|PRIMARY|PARTITION|FOREIGN|IDEMPOTENCY|GROUP|HASH)-KEY=)([A-Za-z0-9]+[_-])*(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH))=(\"[^\"]*\"|\\x27[^\\x27]*\\x27|[^[:space:]\"\\x27]*)"; "\(.k)=[redacted]"; "i")
  | gsub("(?<s>[A-Za-z][A-Za-z0-9+.-]*://)[^/[:space:]@]+@"; "\(.s)[redacted]@")
  | gsub("(?=[A-Za-z+_-]*[0-9])[A-Za-z0-9+_-]{32,}={0,2}"; "[redacted-token]");
