# shellcheck shell=bash

[[ -n "${_RDT_MOD_MESSAGES_LOADED:-}" ]] && return 0
_RDT_MOD_MESSAGES_LOADED=1

_RDT_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_RDT_DIR" == "${BASH_SOURCE[0]}" ]] && _RDT_DIR=.
# shellcheck source=block-root-delete-target-state.sh
[[ -n "${_RDT_STATE_LOADED:-}" ]] || source "$_RDT_DIR/block-root-delete-target-state.sh" || exit 70

rdt_place_msg_to() {
  local head fix last
  if [[ "$2" == outside-tree ]]; then
    head="BLOCKED: recursive delete of $3$RDT_WHY, outside the working tree, the temp directories, the session scratchpad and the roots in block_root_delete_target_allowed_roots."
    fix='Fix: delete only strictly under one of those (put scratch work under the working tree, for example a gitignored .work/), and do not retry the delete with another tool (find -delete, rmtree, git clean).'
    last='Otherwise the user runs it, or lists its root in block_root_delete_target_allowed_roots (only the user can).'
  else
    head="BLOCKED: recursive delete of $3. A protected tree is refused even under the working tree, a temp root or an allowed root."
    fix='Fix: name only the paths inside it you mean to remove, and do not retry the delete with another tool (find -delete, rmtree, git clean); remove a worktree with git worktree remove.'
    last='Otherwise the user runs it, or drops it from block_root_delete_target_protected_trees when it is listed there (only the user can).'
  fi
  if ((RDT_FORCED_RM)); then
    fix='Fix: run git worktree remove without --force. Git then removes a worktree whose only extra files are ignored ones, and refuses one that is locked or holds a modified or untracked file.'
  fi
  printf -v "$1" '%s\n' "$head" "$fix" "$last"
}

rdt_block() {
  local form="$1" target="${2:-}" msg
  case "$form" in
    no-preserve-root)
      printf -v msg '%s\n' \
        'BLOCKED: this is a recursive delete carrying --no-preserve-root.' \
        'Fix: drop --no-preserve-root and name the directory to remove explicitly, under the working tree.'
      ;;
    too-long)
      printf -v msg '%s\n' \
        'BLOCKED: the command is too long to parse, so a recursive delete inside it cannot be ruled out.' \
        'Fix: split it into shorter commands, or write it to a script and run that.'
      ;;
    nesting-too-deep)
      printf -v msg '%s\n' \
        "BLOCKED: substitution nesting deeper than $MAX_SUBST_DEPTH." \
        'Fix: flatten the command substitutions, or assign the inner results to variables in separate commands.'
      ;;
    eval-too-long)
      printf -v msg '%s\n' \
        'BLOCKED: eval, parallel, interpreter-spawned and substitution text exceeds MAX_COMMAND_LEN in total.' \
        'Fix: drop the nested evals or parallel options, or run the inner command on its own.'
      ;;
    too-many-readings)
      printf -v msg '%s\n' \
        'BLOCKED: too many launcher readings to judge every one; flatten the command.' \
        'Fix: drop the repeated launchers, or run the inner command on its own.'
      ;;
    nesting-too-deep-launcher)
      printf -v msg '%s\n' \
        "BLOCKED: launcher or eval nesting deeper than $MAX_SEGMENT_DEPTH; flatten the command." \
        'Fix: drop the repeated launchers, or run the inner command on its own.'
      ;;
    too-many-abbreviations)
      printf -v msg '%s\n' \
        'BLOCKED: too many command segments with abbreviated launcher options to judge every reading; spell the options in full.' \
        'Fix: spell the launcher options in full (flock --wait 5), or split the command into shorter ones.'
      ;;
    bodies-too-long)
      printf -v msg '%s\n' \
        'BLOCKED: substitution bodies exceed MAX_COMMAND_LEN in total.' \
        'Fix: flatten the command substitutions, or assign the inner results to variables in separate commands.'
      ;;
    empty-operand)
      printf -v msg '%s\n' \
        'BLOCKED: this recursive delete has an empty operand ("").' \
        'Fix: name the directory to remove explicitly, or drop the empty word.'
      ;;
    pipeline-target)
      printf -v msg '%s\n' \
        'BLOCKED: this recursive delete takes its target from the pipeline or a grouping, which this guard cannot name.' \
        'Fix: write the directory to remove out literally: as a -Path or -LiteralPath value for a cmdlet, or as the path argument itself for robocopy or a .NET Delete call.'
      ;;
    pipeline-feed)
      printf -v msg '%s\n' \
        'BLOCKED: xargs or parallel runs a recursive delete on items no confined listing produced (read from a file, from the stdin of the shell, or from a command other than find or git ls-files), so this guard cannot name its targets.' \
        'Fix: pipe find <dir> (without -printf, -ls or -exec) or git ls-files into it, through grep, sort, uniq, head or tail at most, or name the targets as operands.'
      ;;
    bare-variable)
      printf -v msg '%s\n' \
        "BLOCKED: this recursive delete targets a bare variable ('$target'), whose value is not known until it runs." \
        'Fix: write the path out literally.'
      ;;
    outside-tree | protected-tree)
      rdt_place_msg_to msg "$form" "$target"
      ;;
    too-many-origins)
      printf -v msg '%s\n' \
        "BLOCKED: too many directory changes to judge every place this delete may run from (more than $MAX_ORIGINS)." \
        'Fix: cd once to an absolute directory, or run the delete as its own command.'
      ;;
    too-many-targets)
      printf -v msg '%s\n' \
        "BLOCKED: too many recursive delete targets to judge (more than $MAX_TARGETS directory-and-target pairs)." \
        'Fix: delete a parent directory, or split the delete into shorter commands.'
      ;;
    too-many-glob-entries)
      printf -v msg '%s\n' \
        "BLOCKED: a glob in this recursive delete reads more than $MAX_GLOB directory entries, files included." \
        'Fix: narrow the glob to the names you mean, or delete the parent directory whole.'
      ;;
    operand-too-long)
      printf -v msg '%s\n' \
        "BLOCKED: this recursive delete names $target." \
        'Fix: check how the command was built; name the directory to remove directly.'
      ;;
    too-slow)
      printf -v msg '%s\n' \
        "BLOCKED: judging where this recursive delete lands ran out of time (a bound of $RDT_DEADLINE seconds for the judgment, $RDT_DEADLINE_ABS for the whole hook)." \
        'Fix: delete fewer targets per command, or cd once to an absolute directory first.'
      ;;
    unplaceable)
      printf -v msg '%s\n' \
        "BLOCKED: recursive delete of $target, which cannot be judged (another user's home, a newline, \`..\` after a glob, or a cd CDPATH may redirect)." \
        'Fix: write the target as an absolute or working-tree-relative path.'
      ;;
    interp-unplaceable)
      printf -v msg '%s\n' \
        "BLOCKED: interpreter code deletes or runs $target, which this guard cannot read: only a plain string literal is judged." \
        'Fix: write the path or command in the code as a plain string literal, or delete with rm -rf <path> as its own command.'
      ;;
    brace)
      printf -v msg '%s\n' \
        "BLOCKED: this recursive delete has a brace expansion ($target) that cannot be judged alternative by alternative." \
        'Fix: write each target out as its own operand.'
      ;;
    brace-too-large)
      printf -v msg '%s\n' \
        "BLOCKED: this recursive delete has a brace expansion ($target) too large to expand in time." \
        'Fix: write each target out as its own operand.'
      ;;
    nul-field)
      printf -v msg '%s\n' \
        "BLOCKED: this recursive delete cannot be judged, because the hook payload's $target carries a NUL byte." \
        'Fix: reissue the tool call; if it repeats, report the malformed payload.'
      ;;
    control-bytes)
      printf -v msg '%s\n' \
        "BLOCKED: recursive delete of $target, whose \$ signs cannot be read as literal or expanded because the command carries every control byte the guard could mark them with." \
        'Fix: remove the control characters from the command.'
      ;;
    judge-error)
      printf -v msg '%s\n' \
        'BLOCKED: judging where this recursive delete lands failed unexpectedly.' \
        'Fix: simplify the command, or run the delete on its own.'
      ;;
    decoder-sink)
      printf -v msg '%s\n' \
        'BLOCKED: decoded text (base64 -d, base32 -d, basenc -d, xxd -r or [Convert]::FromBase64String) is run as a command, by a shell, eval, source, Invoke-Expression or a substitution in command position, so this guard cannot read what would run.' \
        'Fix: decode to a file, read it, and run the commands it holds as commands of their own.'
      ;;
    eval-subst)
      printf -v msg '%s\n' \
        'BLOCKED: eval runs the output of a command substitution, which this guard does not read, so a delete inside it cannot be ruled out.' \
        "Fix: run the commands themselves instead of through eval and \$(...) or backticks."
      ;;
    encoded-unreadable)
      printf -v msg '%s\n' \
        'BLOCKED: this -EncodedCommand is not a literal base64 string of UTF-16LE text this guard can read (printable ASCII, tab and line breaks), so a delete inside it cannot be ruled out.' \
        'Fix: pass the command as -Command text, or run what it holds as a command of its own.'
      ;;
    *)
      printf -v msg '%s\n' \
        "BLOCKED: recursive delete of a filesystem root (normalizes to '$target')." \
        'Fix: name the directory to remove, relative to the working tree. $HOME and ~ are matched as written, not expanded.'
      ;;
  esac
  rdt_emit_tel "blocked" "$form"
  case "$form" in
    pipeline-target | pipeline-feed | bare-variable | outside-tree | protected-tree | unplaceable | interp-unplaceable | brace)
      hook::refuse "${msg%$'\n'}"
      ;;
    *) ;;
  esac
  printf '%s' "$msg" >&2
  exit 2
}
