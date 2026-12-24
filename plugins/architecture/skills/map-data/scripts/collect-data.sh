#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/architecture/lib/github-remote.sh
source "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh"
# shellcheck source=plugins/architecture/lib/json-escape.sh
source "${SCRIPT_DIR%/*/*/*}/lib/json-escape.sh"

usage() {
  cat <<'EOF'
Collect an entity-relationship record from committed schema declarations.
Usage: collect-data.sh [--repo <path>] [--out <file>] [--generated-on <date>] [--live]
  --repo <path>          repository to read (tracked files only)
  --out <file>           where data-model.json is written (default stdout)
  --generated-on <date>  date recorded in the record
  --live                 accepted; no live adapter ships, so the record says so
Writes data-model.json, schema_version 1, one object per line.
Exit: 0 a record was written (including a refusal); 1 the path is not a readable directory; 2 usage.
EOF
}

die() {
  printf 'collect-data.sh: %s\n' "$1" >&2
  exit "$2"
}

repo=""
out_file=""
generated_on=""
live=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --repo)
      [[ $# -ge 2 ]] || die "--repo needs a path" 2
      repo="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path" 2
      out_file="$2"
      shift 2
      ;;
    --generated-on)
      [[ $# -ge 2 ]] || die "--generated-on needs a value" 2
      generated_on="$2"
      shift 2
      ;;
    --live)
      live=1
      shift
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -n "$repo" ]] || repo="."
[[ -d "$repo" ]] || die "not a directory: $repo" 1
repo="$(cd "$repo" && pwd)" || die "unreadable: $repo" 1

if [[ -z "$generated_on" ]]; then
  generated_on="$(git -C "$repo" log -1 --format=%cs 2>/dev/null || true)"
  [[ -n "$generated_on" ]] || generated_on="unknown"
fi

subject="$(basename "$repo")"
remote="$(git -C "$repo" remote get-url origin 2>/dev/null || true)"
if name="$(github_repo_name "$remote")"; then
  subject="$name"
fi

write_record() {
  local status="$1" reason="$2" tier="$3" tool="$4"
  local dest body key sep=""
  body="$(
    {
      printf '{\n'
      printf '  "schema_version": 1,\n'
      printf '  "generated_on": "%s",\n' "$(json_escaped "$generated_on")"
      printf '  "subject": "%s",\n' "$(json_escaped "$subject")"
      printf '  "status": "%s",\n' "$(json_escaped "$status")"
      printf '  "reason": "%s",\n' "$(json_escaped "$reason")"
      printf '  "source_tier": "%s",\n' "$(json_escaped "$tier")"
      printf '  "source_tool": "%s",\n' "$(json_escaped "$tool")"
      for key in mechanisms modules entities attributes relationships mismatches; do
        printf '%s' "$sep"
        emit_array "$key" "$TMP/$key.tsv"
        sep=$',\n'
      done
      printf '\n}\n'
    }
  )"
  if [[ -n "$out_file" ]]; then
    dest="$(dirname "$out_file")"
    mkdir -p "$dest"
    printf '%s' "$body" >"$out_file"
  else
    printf '%s' "$body"
  fi
}

emit_array() {
  local key="$1" file="$2" line first=1
  if [[ ! -s "$file" ]]; then
    printf '  "%s": []' "$key"
    return
  fi
  printf '  "%s": [\n' "$key"
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    if [[ $first -eq 1 ]]; then
      first=0
    else
      printf ',\n'
    fi
    printf '    %s' "$line"
  done <"$file"
  printf '\n  ]'
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
MECH="$TMP/mechanisms.tsv"
MODS="$TMP/modules.tsv"
ENTS="$TMP/entities.tsv"
ATTRS="$TMP/attributes.tsv"
RELS="$TMP/relationships.tsv"
MISMATCHES="$TMP/mismatches.tsv"
for f in "$MECH" "$MODS" "$ENTS" "$ATTRS" "$RELS" "$MISMATCHES"; do : >"$f"; done

refuse() {
  : >"$ENTS"
  : >"$ATTRS"
  : >"$RELS"
  : >"$MISMATCHES"
  write_record refused "$1" none none
  exit 0
}

if [[ "$live" -eq 1 ]]; then
  printf '%s\n' '{"name":"live","tier":"live","shipped":"no","evidence":"--live"}' >"$MECH"
  refuse "live-connection-requested"
fi

if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  refuse "not-a-git-repository"
fi

add_mech() {
  local name="$1" tier="$2" shipped="$3" evidence="$4"
  local esc_name esc_tier esc_shipped esc_ev
  esc_name="$(json_escaped "$name")"
  esc_tier="$(json_escaped "$tier")"
  esc_shipped="$(json_escaped "$shipped")"
  esc_ev="$(json_escaped "$evidence")"
  if ! grep -F -q "\"name\":\"$esc_name\"" "$MECH" 2>/dev/null; then
    printf '{"name":"%s","tier":"%s","shipped":"%s","evidence":"%s"}\n' \
      "$esc_name" "$esc_tier" "$esc_shipped" "$esc_ev" >>"$MECH"
  fi
}

module_of() {
  local rel="$1" first
  first="${rel%%/*}"
  if [[ "$first" == "$rel" ]]; then
    printf '.'
  else
    printf '%s' "$first"
  fi
}

entity_id() {
  local module="$1" name="$2"
  if [[ "$module" == "." ]]; then
    printf '%s' "$name"
  else
    printf '%s/%s' "$module" "$name"
  fi
}

: >"$TMP/prisma.txt"
: >"$TMP/sql.txt"
: >"$TMP/cs.txt"
: >"$TMP/py.txt"
unshipped=0

while IFS= read -r rel || [[ -n "$rel" ]]; do
  [[ -n "$rel" ]] || continue
  case "$rel" in
    data-model.json | data-model.md | data-model.dbml | */data-model.json | */data-model.md | */data-model.dbml)
      continue
      ;;
    *) ;;
  esac
  [[ -f "$repo/$rel" && ! -L "$repo/$rel" ]] || continue
  case "$rel" in
    *.prisma)
      printf '%s\n' "$rel" >>"$TMP/prisma.txt"
      ;;
    *.sql)
      case "$rel" in
        migrations/* | Migrations/* | */migrations/* | */Migrations/*)
          printf '%s\n' "$rel" >>"$TMP/sql.txt"
          ;;
        *) ;;
      esac
      ;;
    *.cs)
      printf '%s\n' "$rel" >>"$TMP/cs.txt"
      ;;
    *.py)
      printf '%s\n' "$rel" >>"$TMP/py.txt"
      ;;
    *) ;;
  esac
done < <(git -C "$repo" ls-files)

add_unshipped() {
  add_mech "$1" "$2" no "$3"
  unshipped=1
}

while IFS= read -r rel; do
  if grep -E -q 'models\.Model' "$repo/$rel"; then
    add_unshipped django model "$rel"
  fi
  if grep -E -q 'sqlalchemy' "$repo/$rel" && grep -E -q 'mapped_column\(|Column\(' "$repo/$rel"; then
    add_unshipped sqlalchemy model "$rel"
  fi
done <"$TMP/py.txt"
while IFS= read -r rel; do
  if grep -E -q '\[ForeignKey' "$repo/$rel"; then
    add_unshipped ef-annotation orm "$rel"
  fi
done <"$TMP/cs.txt"

if [[ -s "$TMP/prisma.txt" ]]; then
  first_prisma="$(head -n 1 "$TMP/prisma.txt")"
  add_mech prisma model yes "$first_prisma"
fi
if [[ -s "$TMP/sql.txt" ]]; then
  first_sql="$(head -n 1 "$TMP/sql.txt")"
  add_mech sql-migration migration yes "$first_sql"
fi

parse_prisma() {
  local rel="$1" module
  module="$(module_of "$rel")"
  awk -v module="$module" -v path="$rel" -v out_ents="$ENTS" -v out_attrs="$ATTRS" -v out_rels="$RELS" -v out_flag="$TMP/prisma-flag" \
    -f "$SCRIPT_DIR/prisma-schema.awk" "$repo/$rel"
}

prisma_flag=""
if [[ -s "$TMP/prisma.txt" ]]; then
  while IFS= read -r rel || [[ -n "$rel" ]]; do
    [[ -n "$rel" ]] || continue
    : >"$TMP/prisma-flag"
    parse_prisma "$rel"
    if [[ -s "$TMP/prisma-flag" ]]; then
      prisma_flag="$(head -n 1 "$TMP/prisma-flag")"
      break
    fi
  done <"$TMP/prisma.txt"
fi

SQL_ENTS="$TMP/sql-entities.tsv"
SQL_ATTRS="$TMP/sql-attributes.tsv"
SQL_RELS="$TMP/sql-relationships.tsv"
sql_bad=0
if [[ -s "$TMP/sql.txt" ]]; then
  : >"$TMP/sql-replay.sql"
  : >"$SQL_ENTS"
  : >"$SQL_ATTRS"
  : >"$SQL_RELS"
  : >"$TMP/sql-flag"
  while IFS= read -r rel || [[ -n "$rel" ]]; do
    [[ -n "$rel" ]] || continue
    {
      printf '%s\n' "-- MAPDATA FILE $rel"
      cat "$repo/$rel"
      printf '\n'
    } >>"$TMP/sql-replay.sql"
  done < <(sort "$TMP/sql.txt")
  awk -v ents="$SQL_ENTS" -v attrs="$SQL_ATTRS" -v rels="$SQL_RELS" -v flag="$TMP/sql-flag" \
    -f "$SCRIPT_DIR/sql-text.awk" -f "$SCRIPT_DIR/sql-schema.awk" -f "$SCRIPT_DIR/sql-migrations.awk" "$TMP/sql-replay.sql"
  if [[ -s "$TMP/sql-flag" ]]; then
    sql_bad=1
  fi
fi

ef_seen=0
ef_bad=0
ef_why=""
ef_evidence=""
EF_ENTS="$TMP/ef-entities.tsv"
EF_ATTRS="$TMP/ef-attributes.tsv"
EF_RELS="$TMP/ef-relationships.tsv"
EF_DECLS="$TMP/ef-declarations.tsv"
: >"$EF_ENTS"
: >"$EF_ATTRS"
: >"$EF_RELS"
ef_id='[A-Za-z_][A-Za-z0-9_]*'
ef_decls_ready=0
EF_MEMBER=""
EF_NAV=""
EF_OPT=""
cfg_entity=""
cfg_builder=""

ef_load_decls() {
  [[ "$ef_decls_ready" -eq 0 ]] || return 0
  ef_decls_ready=1
  : >"$EF_DECLS"
  sed 's:^:./:' "$TMP/cs.txt" | tr '\n' '\0' |
    (cd "$repo" && xargs -0 awk -f "$SCRIPT_DIR/csharp-members.awk" >>"$EF_DECLS")
}

ef_decl_type() {
  EF_M="$1" EF_C="$2" EF_P="$3" awk -F'\t' '
    $2 == ENVIRON["EF_C"] && $3 == ENVIRON["EF_P"] { any[$4] = 1; if ($1 == ENVIRON["EF_M"]) here[$4] = 1 }
    END {
      for (t in here) { n++; ty = t }
      if (n == 0) for (t in any) { n++; ty = t }
      if (n == 1) print ty
    }
  ' "$EF_DECLS"
}

ef_lambda_member() {
  local re="$1"'[[:space:]]*\([[:space:]]*\(?('"$ef_id"')\)?[[:space:]]*=>[[:space:]]*('"$ef_id"')\.('"$ef_id"')[[:space:]]*\)'
  EF_MEMBER=""
  [[ "$2" =~ $re ]] && [[ "${BASH_REMATCH[1]}" == "${BASH_REMATCH[2]}" ]] && EF_MEMBER="${BASH_REMATCH[3]}"
  [[ -n "$EF_MEMBER" ]]
}

ef_nav_target() {
  local ty re
  ef_load_decls
  EF_NAV=""
  ty="$(ef_decl_type "$1" "$2" "$3")"
  ty="${ty%\?}"
  if [[ "$4" == collection ]]; then
    re='^(ICollection|List|IList|IEnumerable|HashSet)<('"$ef_id"')>$'
    [[ "$ty" =~ $re ]] && EF_NAV="${BASH_REMATCH[2]}"
  else
    re='^('"$ef_id"')$'
    [[ "$ty" =~ $re ]] && EF_NAV="${BASH_REMATCH[1]}"
  fi
  [[ -n "$EF_NAV" ]]
}

ef_optional() {
  local ty
  ef_load_decls
  ty="$(ef_decl_type "$1" "$2" "$3")"
  case "$ty" in
    *"?" | "Nullable<"* | "System.Nullable<"*) EF_OPT=yes ;;
    int | uint | long | ulong | short | ushort | byte | sbyte | Guid | System.Guid | DateTime | DateTimeOffset) EF_OPT=no ;;
    *) return 1 ;;
  esac
}

ef_config_class() {
  local needle='IEntityTypeConfiguration<' rest re
  cfg_entity=""
  cfg_builder=""
  rest="${1//"$needle"/}"
  [[ $((${#1} - ${#rest})) -eq ${#needle} ]] || return 0
  re='class[[:space:]]+'"$ef_id"'[^{;]*IEntityTypeConfiguration<('"$ef_id"')>'
  [[ "$1" =~ $re ]] || return 0
  cfg_entity="${BASH_REMATCH[1]}"
  re='Configure[[:space:]]*\([[:space:]]*EntityTypeBuilder<'"$cfg_entity"'>[[:space:]]+('"$ef_id"')[[:space:]]*\)'
  if [[ "$1" =~ $re ]]; then
    cfg_builder="${BASH_REMATCH[1]}"
  else
    cfg_entity=""
  fi
  return 0
}

set -f
while IFS= read -r rel || [[ -n "$rel" ]]; do
  [[ -n "$rel" ]] || continue
  grep -E -q 'Has(One|Many|ForeignKey)' "$repo/$rel" || continue
  ef_seen=1
  ef_evidence="$rel"
  module="$(module_of "$rel")"
  flattened="$(sed -E 's://.*$::' "$repo/$rel" | tr '\n' ' ')"
  ef_config_class "$flattened"
  IFS=';' read -r -a statements <<<"$flattened"
  for part in "${statements[@]}"; do
    [[ "$part" == *HasOne* || "$part" == *HasMany* || "$part" == *HasForeignKey* ]] || continue
    configured="" one="" many="" one_nav="" many_nav="" fk="" principal=""
    if [[ "$part" == *HasPrincipalKey* ]]; then
      [[ "$part" =~ HasPrincipalKey\(\"([A-Za-z_][A-Za-z0-9_]*)\"\) ]] && principal="${BASH_REMATCH[1]}"
      if [[ -z "$principal" ]] && ef_lambda_member HasPrincipalKey "$part"; then principal="$EF_MEMBER"; fi
      if [[ -z "$principal" ]]; then
        ef_bad=1
        break
      fi
    fi
    [[ "$part" =~ Entity\<([A-Za-z_][A-Za-z0-9_]*)\> ]] && configured="${BASH_REMATCH[1]}" # portability-ok: C# generic type argument, not a GNU \< \> word boundary
    if [[ -z "$configured" && -n "$cfg_builder" ]]; then
      root="${part%%Has[OM]*}"
      re='(^|[^A-Za-z0-9_.])'"$cfg_builder"'[[:space:]]*\.[[:space:]]*$'
      [[ "$root" =~ $re ]] && configured="$cfg_entity"
    fi
    [[ "$part" =~ HasOne\<([A-Za-z_][A-Za-z0-9_]*)\> ]] && one="${BASH_REMATCH[1]}"   # portability-ok: C# generic type argument, not a GNU \< \> word boundary
    [[ "$part" =~ HasMany\<([A-Za-z_][A-Za-z0-9_]*)\> ]] && many="${BASH_REMATCH[1]}" # portability-ok: C# generic type argument, not a GNU \< \> word boundary
    [[ "$part" =~ HasForeignKey\(\"([A-Za-z_][A-Za-z0-9_]*)\"\) ]] && fk="${BASH_REMATCH[1]}"
    if [[ -z "$fk" ]] && ef_lambda_member HasForeignKey "$part"; then fk="$EF_MEMBER"; fi
    if [[ -z "$configured" || -z "$fk" ]]; then
      ef_bad=1
      break
    fi
    if [[ -z "$one" ]] && ef_lambda_member HasOne "$part"; then one_nav="$EF_MEMBER"; fi
    if [[ -z "$many" ]] && ef_lambda_member HasMany "$part"; then many_nav="$EF_MEMBER"; fi
    if [[ -n "$one_nav" ]]; then
      if ! ef_nav_target "$module" "$configured" "$one_nav" reference; then
        ef_bad=1
        ef_why="$configured.$one_nav is not declared as a reference to one entity type"
        break
      fi
      one="$EF_NAV"
    fi
    if [[ -n "$many_nav" ]]; then
      if ! ef_nav_target "$module" "$configured" "$many_nav" collection; then
        ef_bad=1
        ef_why="$configured.$many_nav is not declared as a collection of one entity type"
        break
      fi
      many="$EF_NAV"
    fi
    if [[ -n "$one" && -n "$many" ]]; then
      ef_bad=1
      break
    fi
    kind="" fk_entity="" pk_entity=""
    if [[ -n "$one" && "$part" == *WithMany* ]]; then
      fk_entity="$configured"
      pk_entity="$one"
      kind="one-to-many"
    elif [[ -n "$many" && "$part" == *WithOne* ]]; then
      fk_entity="$many"
      pk_entity="$configured"
      kind="one-to-many"
    elif [[ -n "$one" && -z "$one_nav" && "$part" == *WithOne* ]]; then
      fk_entity="$configured"
      pk_entity="$one"
      kind="one-to-one"
    else
      ef_bad=1
      break
    fi
    optional=""
    if [[ "$part" =~ IsRequired\(false\) ]]; then
      optional="yes"
    elif [[ "$part" =~ IsRequired\((true)?\) ]]; then
      optional="no"
    elif [[ "$part" == *IsRequired* ]]; then
      ef_bad=1
      ef_why="IsRequired takes an argument other than true or false"
      break
    elif ef_optional "$module" "$fk_entity" "$fk"; then
      optional="$EF_OPT"
    else
      ef_bad=1
      ef_why="$fk_entity.$fk has no declared type that settles whether it is nullable"
      break
    fi
    case "$kind/$optional" in
      one-to-one/yes) token='|o--o|' ;;
      one-to-one/*) token='||--o|' ;;
      */yes) token='|o--o{' ;;
      *) token='||--o{' ;;
    esac
    from="$(entity_id "$module" "$fk_entity")"
    to="$(entity_id "$module" "$pk_entity")"
    for entity in "$fk_entity" "$pk_entity"; do
      eid="$(entity_id "$module" "$entity")"
      esc_id="$(json_escaped "$eid")"
      if ! grep -F -q "\"id\":\"$esc_id\"" "$EF_ENTS"; then
        printf '{"id":"%s","name":"%s","module":"%s","evidence":"%s"}\n' \
          "$esc_id" "$(json_escaped "$entity")" "$(json_escaped "$module")" "$(json_escaped "$rel")" >>"$EF_ENTS"
      fi
    done
    printf '{"from":"%s","to":"%s","cardinality":"%s","columns":"%s","references":"%s","optional":"%s","kind":"%s","evidence":"%s","tool":"ef-fluent"}\n' \
      "$(json_escaped "$from")" "$(json_escaped "$to")" "$token" "$(json_escaped "$fk")" "$(json_escaped "$principal")" "$optional" "$kind" "$(json_escaped "$rel")" >>"$EF_RELS"
    printf '{"entity":"%s","name":"%s","type":"declared","nullable":"%s","pk":"no","fk":"yes","evidence":"%s"}\n' \
      "$(json_escaped "$from")" "$(json_escaped "$fk")" "$optional" "$(json_escaped "$rel")" >>"$EF_ATTRS"
  done
  [[ "$ef_bad" -eq 0 ]] || break
done <"$TMP/cs.txt"
set +f

if [[ "$ef_seen" -eq 1 ]]; then
  add_mech ef-fluent orm yes "$ef_evidence"
fi

if [[ "$unshipped" -eq 1 ]]; then
  refuse "partial-read"
fi
if [[ -n "$prisma_flag" ]]; then
  refuse "$prisma_flag"
fi

winner_tool="none"
winner_tier="none"
if [[ -s "$TMP/prisma.txt" ]]; then
  winner_tool="prisma"
  winner_tier="model"
elif [[ "$ef_seen" -eq 1 ]]; then
  winner_tool="ef-fluent"
  winner_tier="orm"
elif [[ -s "$TMP/sql.txt" ]]; then
  winner_tool="sql-migration"
  winner_tier="migration"
else
  refuse "no-declared-schema"
fi

not_compared=0
note_not_compared() {
  printf '{"kind":"not-compared","detail":"%s","evidence":"%s"}\n' \
    "$(json_escaped "$1 was not compared with $winner_tool: $2")" "$(json_escaped "$3")" >>"$MISMATCHES"
  not_compared=$((not_compared + 1))
}

if [[ "$ef_bad" -eq 1 ]]; then
  ef_why="${ef_why:-a chain outside the readable subset}"
  if [[ "$winner_tool" == "ef-fluent" ]]; then
    printf 'collect-data.sh: ef-fluent unreadable: %s (%s)\n' "$ef_why" "$ef_evidence" >&2
    refuse "ef-fluent-unreadable"
  fi
  note_not_compared ef-fluent "an Entity Framework chain is not in the readable subset: $ef_why" "$ef_evidence"
else
  cat "$EF_ENTS" >>"$ENTS"
  cat "$EF_ATTRS" >>"$ATTRS"
  cat "$EF_RELS" >>"$RELS"
fi
if [[ "$sql_bad" -eq 1 ]]; then
  [[ "$winner_tool" != "sql-migration" ]] || refuse "sql-alter-unreadable"
  note_not_compared sql-migration "an ALTER TABLE form or foreign-key clause is not in the readable subset" "$first_sql"
elif [[ -s "$TMP/sql.txt" ]]; then
  cat "$SQL_ENTS" >>"$ENTS"
  cat "$SQL_ATTRS" >>"$ATTRS"
  cat "$SQL_RELS" >>"$RELS"
fi

mark_fk() {
  awk '
    FNR == NR && /"from":/ {
      # columns field
      line = $0
      if (match(line, /"from":"[^"]+"/)) {
        from = substr(line, RSTART + 8, RLENGTH - 9)
      }
      if (match(line, /"columns":"[^"]+"/)) {
        cols = substr(line, RSTART + 11, RLENGTH - 12)
        n = split(cols, c, ",")
        for (i = 1; i <= n; i++) fk[from SUBSEP c[i]] = 1
      }
      next
    }
    {
      line = $0
      if (match(line, /"entity":"[^"]+"/)) {
        ent = substr(line, RSTART + 10, RLENGTH - 11)
      } else ent = ""
      if (match(line, /"name":"[^"]+"/)) {
        name = substr(line, RSTART + 8, RLENGTH - 9)
      } else name = ""
      if (ent != "" && name != "" && (ent SUBSEP name) in fk)
        sub(/"fk":"no"/, "\"fk\":\"yes\"")
      print
    }
  ' "$RELS" "$ATTRS" >"$TMP/attrs-marked.json"
  mv "$TMP/attrs-marked.json" "$ATTRS"
}
if [[ -s "$RELS" && -s "$ATTRS" ]]; then
  mark_fk
fi

shipped_tools="$(grep -c '"shipped":"yes"' "$MECH" || true)"
if [[ $((${shipped_tools:-0} - not_compared)) -ge 2 ]]; then
  awk -v winner="$winner_tool" -v mismatches="$MISMATCHES" \
    -f "$SCRIPT_DIR/record-field.awk" -f "$SCRIPT_DIR/tier-mismatches.awk" "$RELS"
fi

keep_rows() {
  awk -v key="$2" -v want="$3" -v contains="$4" -f "$SCRIPT_DIR/record-field.awk" -f - "$1" >"$1.keep" <<'AWK'
{
  v = field($0, key)
  if (contains ? index(v, want) > 0 : v == want) print
}
AWK
  mv "$1.keep" "$1"
}

keep_rows "$RELS" tool "$winner_tool" 0

if grep -F -q '"cardinality":"unknown"' "$RELS"; then
  refuse "unknown-cardinality"
fi

case "$winner_tool" in
  prisma) ext=".prisma" ;;
  sql-migration) ext=".sql" ;;
  ef-fluent) ext=".cs" ;;
  *) ext="" ;;
esac
keep_rows "$ENTS" evidence "$ext" 1
keep_rows "$ATTRS" evidence "$ext" 1

sed -n 's/.*"module":"\([^"]*\)".*/{"id":"\1"}/p' "$ENTS" | sort -u >"$MODS"

for f in "$MECH" "$MODS" "$ENTS" "$ATTRS" "$RELS" "$MISMATCHES"; do sort -o "$f" "$f"; done

write_record drawn "" "$winner_tier" "$winner_tool"
exit 0
