def redact_credentials: gsub("(?<![A-Za-z0-9_-])(?<k>DATABASE_URL|CONNECTION_STRING|(AWS|GITHUB|GH)_[A-Za-z0-9_]*|([A-Za-z0-9_]*_)?(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH)|--?(?!(SORT|CACHE|PRIMARY|PARTITION|FOREIGN|IDEMPOTENCY|GROUP|HASH)-KEY=)([A-Za-z0-9]+[_-])*(TOKEN|KEY|SECRET|PASSWORD|PASSWD|CREDENTIALS?|AUTH))=(\"[^\"]*\"|\\x27[^\\x27]*\\x27|[^[:space:]\"\\x27]*)"; "\(.k)=[redacted]"; "i")
  | gsub("(?<s>[A-Za-z][A-Za-z0-9+.-]*://)[^/[:space:]@]+@"; "\(.s)[redacted]@");
def redact: tostring | gsub("[\\p{Cc}\\p{Cf}]"; "")
  | redact_credentials
  | gsub("(?=[A-Za-z+/_-]*[0-9])(?=[A-Z0-9+/_-]*[a-z])(?=[a-z0-9+/_-]*[A-Z])[A-Za-z0-9+/_-]{32,}={0,2}"; "[redacted-token]")
  | gsub("(?=[A-Za-z+_-]*[0-9])[A-Za-z0-9+_-]{32,}={0,2}"; "[redacted-token]");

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
