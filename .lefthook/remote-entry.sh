#!/bin/sh
event=$1 job=$2 script=$3
shift 3
resolve_head_fast() {
  _rh_git="$1/.git"
  if [ -f "$_rh_git" ]; then
    IFS= read -r _rh_line <"$_rh_git" || return 1
    case "$_rh_line" in
      'gitdir: '*)
        _rh_git=${_rh_line#'gitdir: '}
        case "$_rh_git" in
          /* | [A-Za-z]:/* | [A-Za-z]:\\*) ;;
          *) _rh_git="$1/$_rh_git" ;;
        esac
        ;;
      *) return 1 ;;
    esac
  fi
  [ -f "$_rh_git/HEAD" ] || return 1
  IFS= read -r _rh_line <"$_rh_git/HEAD" || return 1
  case "$_rh_line" in
    'ref: '*)
      _rh_ref=${_rh_line#'ref: '}
      if [ -f "$_rh_git/$_rh_ref" ]; then
        IFS= read -r _head <"$_rh_git/$_rh_ref" || return 1
        [ -n "$_head" ] || return 1
        return 0
      fi
      return 1
      ;;
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*)
      _head=$_rh_line
      return 0
      ;;
    *) return 1 ;;
  esac
}
assemble_remote_plugin() {
  _s=$1
  ASSEMBLED_SCRIPT=$_s
  case "$_s" in
    */plugins/*/*) ;;
    *) return 0 ;;
  esac
  _root=${_s%/plugins/*}
  _rel=${_s#"$_root"/}
  _after=${_rel#plugins/}
  _plugin=${_after%%/*}
  _has_manifest=0
  if [ -f "$_root/scripts/plugin-bundles.txt" ]; then
    _has_manifest=1
  elif [ -d "$_root/scripts/plugin-bundles.d" ]; then
    for _m in "$_root/scripts/plugin-bundles.d"/*.txt; do
      if [ -f "$_m" ]; then
        _has_manifest=1
        break
      fi
    done
  fi
  if [ "$_has_manifest" -eq 0 ]; then
    return 0
  fi
  _cache_root="$_root/.dist/remote-hooks"
  _plugin_rel=${_rel#"plugins/$_plugin/"}
  _head=""
  _is_lefthook_remote=0
  case "$_s" in
    */.git/info/lefthook-remotes/*) _is_lefthook_remote=1 ;;
    *) ;;
  esac
  if ! resolve_head_fast "$_root"; then
    _head=""
    if command -v git >/dev/null 2>&1; then
      _head=$(
        unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY
        git -C "$_root" rev-parse HEAD 2>/dev/null || true
      )
    fi
  fi
  if [ -n "$_head" ] && [ "$_is_lefthook_remote" -eq 0 ] && command -v git >/dev/null 2>&1; then
    _dirty=$(
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY
      git -C "$_root" status --porcelain -- "plugins/$_plugin" lib docs/contracts package.json shared-files.json shared-files.mjs scripts/prepare-shared-files.sh scripts/plugin-bundles.txt scripts/plugin-bundles.d scripts/plugin-bundle-parts.txt scripts/shared-copy-parts.txt 2>/dev/null || true
    )
    if [ -n "$_dirty" ]; then
      _head=""
    fi
  fi
  if [ -n "$_head" ]; then
    _target="$_cache_root/$_head/plugins/$_plugin"
    if [ -f "$_target/$_plugin_rel" ]; then
      ASSEMBLED_SCRIPT="$_target/$_plugin_rel"
      return 0
    fi
    _stage_parent="$_cache_root/$_head/plugins"
  else
    _stage_parent="$_cache_root/dirty/plugins"
    _target=""
  fi
  _has_bundle=0
  for _manifest in "$_root/scripts/plugin-bundles.txt" "$_root/scripts/plugin-bundles.d"/*.txt; do
    [ -f "$_manifest" ] || continue
    while IFS=' 	' read -r _src _dst _rest; do
      case "$_src" in
        '' | '#'*) continue ;;
        *) ;;
      esac
      case "$_dst" in
        "plugins/$_plugin/"*)
          _has_bundle=1
          break
          ;;
        *) ;;
      esac
    done <"$_manifest"
    [ "$_has_bundle" -eq 1 ] && break
  done
  if [ "$_has_bundle" -eq 0 ]; then
    return 0
  fi
  if [ -f "$_root/scripts/prepare-shared-files.sh" ]; then sh "$_root/scripts/prepare-shared-files.sh" || return 1; fi
  mkdir -p "$_stage_parent" || return 1
  _stage="$_stage_parent/.${_plugin}.$$"
  rm -rf "$_stage"
  cp -Rp "$_root/plugins/$_plugin" "$_stage" || {
    rm -rf "$_stage"
    return 1
  }
  _cr=$(printf '\r')
  for _manifest in "$_root/scripts/plugin-bundles.txt" "$_root/scripts/plugin-bundles.d"/*.txt; do
    [ -f "$_manifest" ] || continue
    while IFS=' 	' read -r _src _dst _rest; do
      case "$_src" in
        '' | '#'*) continue ;;
        *) ;;
      esac
      _dst=${_dst%"$_cr"}
      [ -n "$_dst" ] || continue
      case "$_dst" in
        "plugins/$_plugin/"*)
          _sub=${_dst#"plugins/$_plugin/"}
          _dst_dir="$_stage/${_sub%/*}"
          mkdir -p "$_dst_dir" || {
            rm -rf "$_stage"
            return 1
          }
          cp -p "$_root/$_src" "$_stage/$_sub" || {
            rm -rf "$_stage"
            return 1
          }
          for _parts in "$_root/scripts/plugin-bundle-parts.txt" "$_root/scripts/shared-copy-parts.txt"; do
            [ -f "$_parts" ] || continue
            while IFS=' 	' read -r _p_can _p_part _p_rest; do
              case "$_p_can" in
                '' | '#'*) continue ;;
                *) ;;
              esac
              _p_part=${_p_part%"$_cr"}
              [ "$_p_can" = "$_src" ] && [ -n "$_p_part" ] || continue
              cp -p "$_root/$_p_part" "$_dst_dir/${_p_part##*/}" || {
                rm -rf "$_stage"
                return 1
              }
            done <"$_parts"
          done
          ;;
        *) ;;
      esac
    done <"$_manifest"
  done
  if [ -n "$_target" ]; then
    if [ -d "$_target" ]; then
      rm -rf "$_stage"
    else
      if ! mv "$_stage" "$_target" 2>/dev/null; then
        rm -rf "$_stage"
      else
        rm -rf "${_target:?}/.${_plugin}.$$"
      fi
    fi
    for _old in "$_cache_root"/*; do
      [ -d "$_old" ] || continue
      case "${_old##*/}" in
        "$_head" | dirty) continue ;;
        *) rm -rf "$_old" 2>/dev/null || true ;;
      esac
    done
    ASSEMBLED_SCRIPT="$_target/$_plugin_rel"
  else
    ASSEMBLED_SCRIPT="$_stage/$_plugin_rel"
  fi
}
should_skip() {
  [ "${CHECKS_NO_BYPASS:-0}" != 1 ] || return 1
  _sk="${SKIP_PLUGIN_GIT_HOOKS:-}"
  [ -n "$_sk" ] || return 1
  case "$_sk" in
    1 | all) return 0 ;;
    *) ;;
  esac
  _sk_rest="$_sk,"
  while [ -n "$_sk_rest" ]; do
    _sk_tok=${_sk_rest%%,*}
    _sk_rest=${_sk_rest#*,}
    while [ "${_sk_tok# }" != "$_sk_tok" ]; do _sk_tok=${_sk_tok# }; done
    while [ "${_sk_tok% }" != "$_sk_tok" ]; do _sk_tok=${_sk_tok% }; done
    if [ -n "$_sk_tok" ] && { [ "$_sk_tok" = "$1" ] || { [ -n "${2:-}" ] && [ "$_sk_tok" = "$2" ]; }; }; then
      return 0
    fi
  done
  return 1
}
unskippable=0
group=
case "$job" in
  guardrails-remote-pre-commit-content | guardrails-remote-pre-push-content) unskippable=1 ;;
  bash-format-remote-format | bash-format-remote-lint) group=bash-format-remote ;;
  javascript-format-remote-format | javascript-format-remote-lint) group=javascript-format-remote ;;
  python-format-remote-format | python-format-remote-lint) group=python-format-remote ;;
  *) ;;
esac
if [ "$unskippable" -eq 0 ] && should_skip "$job" "${job#*-remote-}"; then
  printf 'SKIPPED: %s (SKIP_PLUGIN_GIT_HOOKS=%s)\n' "$job" "$SKIP_PLUGIN_GIT_HOOKS" >&2
  exit 0
fi
if ! assemble_remote_plugin "$script"; then
  printf '%s failed: could not assemble plugin bundle for %s\n' "$job" "$script" >&2
  exit 1
fi
script=$ASSEMBLED_SCRIPT
dirty_stage=""
case "$script" in
  */.dist/remote-hooks/dirty/plugins/.*/*)
    _d_prefix="${script%%/.dist/remote-hooks/dirty/plugins/*}/.dist/remote-hooks/dirty/plugins/"
    _d_rest="${script#"$_d_prefix"}"
    dirty_stage="${_d_prefix}${_d_rest%%/*}"
    trap 'rm -rf "$dirty_stage"' EXIT
    ;;
  *) ;;
esac
if [ "$unskippable" -eq 1 ]; then
  CHECKS_NO_BYPASS=1 sh "$script" "$@" && exit 0
  exit $?
fi
sh "$script" "$@" && exit 0
rc=$?
if [ -n "$group" ]; then
  set -- "    - name: $group" "      group:" "        jobs:" "          - name: $job" "            skip: true"
else
  set -- "    - name: $job" "      skip: true"
fi
printf '%s\n' \
  "$job failed (exit $rc): fix what it reports above." \
  "Only if the job itself is broken, skip it in this clone with an untracked lefthook-local.yml (list it in .git/info/exclude):" \
  "$event:" \
  "  jobs:" \
  "$@" \
  "Run lefthook install once the fix is on main, then delete the skip:" \
  "https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/check-placement-adopting-git-hooks.md#when-a-remote-job-breaks" >&2
exit "$rc"
