#!/usr/bin/env bash
set -euo pipefail

mode="${1:?usage: print-bash-traces.sh <errors|commands>}"
out="${OUT:?OUT must be set}"
if [[ "$mode" != errors && "$mode" != commands ]]; then
  echo "unknown mode: $mode" >&2
  exit 2
fi

token=$(openssl rand -hex 16)
echo "::stop-commands::$token"
for results in "$out"/*/results.json; do
  if [[ ! -f "$results" ]]; then
    echo "no results.json, so no traces to read"
    continue
  fi
  jq -r '.cases[]? as $c | $c.arms // {} | to_entries[] | .key as $arm
    | .value // [] | to_entries[]
    | [($c.name // $c.dir // "case"), $arm, (.key + 1 | tostring), (.value.tracePath // "")]
    | @tsv' "$results" |
    while IFS=$'\t' read -r name arm run trace; do
      echo "== $name, $arm arm, run $run"
      if [[ ! -f "$trace" ]]; then
        echo "   trace not found"
        continue
      fi
      if [[ "$mode" == errors ]]; then
        jq -nrR '
          def tail_cut: if length > 2620 then .[:120] + " … " + .[-2500:] else . end;
          def key_lines:
            [split("\n")[]
              | select(test("FATAL|Check failed|ERROR:|No usable sandbox|Permission denied|Operation not permitted|EACCES|EPERM|ENOENT|errno")
                       and (contains(".bashrc: Permission denied") | not))
              | .[:300]]
            | reduce .[] as $l ([]; if index([$l]) then . else . + [$l] end)
            | .[:15] | join("\n");
          [inputs | fromjson? | objects] as $m
          | ([$m[] | select(.type == "assistant") | .message.content[]? | objects
              | select(.type == "tool_use" and .name == "Bash" and (.id | type) == "string")
              | {key: .id, value: (.input.command // "" | tostring)}] | from_entries) as $bash
          | [$m[] | select(.type == "user") | .message.content[]? | objects
              | select(.type == "tool_result" and .is_error == true)
              | (.tool_use_id // "" | tostring) as $id
              | select($bash | has($id))
              | {cmd: $bash[$id],
                 out: (.content | if type == "array" then map(objects | select(.type == "text") | .text | tostring) | join("\n") else tostring end)}]
          | "   \(length) Bash error(s), showing up to 20",
            (.[:20][] | "   $ \(.cmd[:300] | tojson)\n     -> \(.out | tail_cut | tojson)\(.out | key_lines | if . == "" then "" else "\n     key: \(tojson)" end)")
        ' "$trace" || echo "   could not read the trace"
      else
        jq -nrR '
          [inputs | fromjson? | objects | select(.type == "assistant") | .message.content[]? | objects
            | select(.type == "tool_use" and .name == "Bash") | (.input.command // "" | tostring)]
          | "   \(length) Bash command(s), showing up to 40",
            (.[:40][] | "   $ \(.[:300] | tojson)")
        ' "$trace" || echo "   could not read the trace"
      fi
    done || echo "could not read $results"
done
echo "::$token::"
