# shellcheck shell=bash
USER_SSH_COMMAND="$(git config --global --includes --get core.sshCommand 2>/dev/null || git config --system --includes --get core.sshCommand 2>/dev/null || printf ssh)"
export GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never
export GIT_CONFIG_COUNT=10 \
  GIT_CONFIG_KEY_0=core.fsmonitor GIT_CONFIG_VALUE_0=false \
  GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null \
  GIT_CONFIG_KEY_2=core.sshCommand GIT_CONFIG_VALUE_2="$USER_SSH_COMMAND" \
  GIT_CONFIG_KEY_3=protocol.allow GIT_CONFIG_VALUE_3=never \
  GIT_CONFIG_KEY_4=protocol.file.allow GIT_CONFIG_VALUE_4=always \
  GIT_CONFIG_KEY_5=protocol.https.allow GIT_CONFIG_VALUE_5=always \
  GIT_CONFIG_KEY_6=protocol.ssh.allow GIT_CONFIG_VALUE_6=always \
  GIT_CONFIG_KEY_7=protocol.ext.allow GIT_CONFIG_VALUE_7=never \
  GIT_CONFIG_KEY_8=core.gitProxy GIT_CONFIG_VALUE_8="" \
  GIT_CONFIG_KEY_9=remote.origin.uploadpack GIT_CONFIG_VALUE_9=git-upload-pack

on_windows=false
case "$(uname -s 2>/dev/null || true)" in
  MINGW* | MSYS* | CYGWIN*) on_windows=true ;;
  *) ;;
esac

fallbacks=()
if ! $on_windows && realpath -e / >/dev/null 2>&1; then
  canon_dir() { realpath -e -- "$1" 2>/dev/null; }
else
  $on_windows || fallbacks+=("realpath -e: cd -P")
  canon_dir() { [[ -d "$1" ]] && (cd -P -- "$1" 2>/dev/null && pwd -P); }
fi
find_printf=true
find / -maxdepth 0 -printf '' >/dev/null 2>&1 || find_printf=false
$find_printf || fallbacks+=("find -printf: readlink")
command -v timeout >/dev/null 2>&1 || command -v gtimeout >/dev/null 2>&1 || fallbacks+=("timeout: shell watchdog")
