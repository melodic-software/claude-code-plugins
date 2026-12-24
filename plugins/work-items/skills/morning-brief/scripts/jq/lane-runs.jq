def num(re): [match(re; "i") | .captures[0].string | tonumber] | first;
def tok($k): [match("(?:^|[^A-Za-z0-9_-])" + $k + "=([A-Za-z0-9._:/,\\[\\]-]+)") | .captures[0].string | sub("[.,]+$"; "")] | first;
def count: if type == "number" and . >= 0 and . == floor then . else null end;
def turns_of($recs): ($recs | map(.turns | count) | first) // num("\"num_turns\":([0-9]+)") // num("after ([0-9]+) turns, exceeding");
def cap_of($recs): ($recs | map(.maxTurns | count) | first) // num("configured maximum of ([0-9]+)");
def klass($recs):
  ($recs | map(.class)) as $c
  | if $c | index("rate-limit") then "rate-limit"
    elif $c | index("auth") then "auth"
    elif ($c | index("max-turns")) or test("error_max_turns|exceeding the configured maximum of [0-9]+|maximum number of turns"; "i") then "max-turns"
    elif $c | index("review-unposted") then "review-unposted"
    else "other" end;
def n_class($class): map(select(.class == $class)) | length;
def hot($cap): $cap != null and . != null and . * 100 >= 80 * $cap;
def median: if length == 0 then null elif length % 2 == 1 then .[length / 2 | floor] else (.[length / 2 - 1] + .[length / 2]) / 2 end;
def records:
  [ split("lane-outcome ")[1:9][] | .[:1100] | split("}") as $p
    | first(range(1; $p | length) as $k | $p[:$k] | join("}") + "}" | fromjson? | objects) ]
  | map(select(.v == 1 and (.credential | type) == "object" and ((.fallback // {}) | type) == "object"));
def lane_runs($wf):
  ($ann[0]) as $texts
  | ($wf | sub("\\.ya?ml$"; "")) as $lane
  | [ ($runs[0][$wf] // [])[]
    | select(.status == "completed" and .conclusion != "skipped" and .conclusion != null)
    | select((.created_at | fromdateiso8601) >= $since)
    | ($texts[(.id | tostring)] | if . == null then null else split("\n") | map(select(test("\"handoff\":true") | not)) | join("\n") end) as $t
    | (if $t != null then ($t | records | map(select(.handoff != true))) else [] end) as $recs
    | (if $t != null then ($t | tok("activity")) else null end) as $act
    | . + {
        read: ($t != null),
        record: ($recs | length > 0),
        shell: ($recs | any(.shellFailed == true or .class == "shell-failed")),
        failed: (.conclusion | IN("failure", "timed_out", "startup_failure")),
        turns: (if $t != null then ($t | turns_of($recs)) else null end),
        cap: (if $t != null then ($t | cap_of($recs)) else null end),
        head: (((.event // "") | startswith("pull_request")) or .event == "workflow_run"),
        number: ([(.display_title // "") | capture(" #(?<n>[0-9]+)$") | .n] | first),
        name: (if $act != null and $act != $lane then "\($lane) / \($act)" else $lane end),
        profile: "unknown",
        models: ([$recs[] | .models // [] | .[] | strings] | unique)
      }
    | . + {
        key: (if .head then "head \(.head_sha)" elif .number then "\(.event) #\(.number)" else "title \(.display_title)" end)
      }
    | . + {class: (if .failed | not then null
                   elif .conclusion != "failure" then "other"
                   elif .read then ($t | klass($recs))
                   else "unread" end)}
  ];
