#!/usr/bin/env bash
holders_live_targets_z() {
  perl -e '
    use strict;
    use warnings;
    my ($root, $mode) = @ARGV;
    sub user_manager {
      my ($base, $pid, $allow_pam) = @_;
      open(my $group, "<", "$base/$pid/cgroup") or return 0;
      my $scope = <$group> // "";
      return 0 unless $scope eq "0::/user.slice/user-$>.slice/user\@$>.service/init.scope\n";
      open(my $info, "<", "$base/$pid/stat") or return 0;
      my $line = <$info> // "";
      return 1 if $line =~ /^\d+ \(systemd\) [^[:space:]] 1 /;
      return 0 unless $allow_pam && $line =~ /^\d+ \(\(sd-pam\)\) [^[:space:]] (\d+) /;
      return user_manager($base, $1, 0);
    }
    opendir(my $procs, $root) or exit 1;
    while (my $pid = readdir($procs)) {
      next unless $pid =~ /^\d+$/;
      next if $pid == $$;
      my $p = "$root/$pid";
      my $owned = -o $p;
      my $cwd = readlink("$p/cwd");
      if (!defined $cwd) {
        next unless $owned && -d $p;
        open(my $state, "<", "$p/stat") or do { next unless -d $p; exit 1 };
        my $stat = <$state>;
        if (!defined $stat) { next unless -d $p; exit 1 }
        next if $stat =~ /\) [ZX] /;
        next if user_manager($root, $pid, 1);
        if (!(-e "$p/environ" && !-o "$p/environ")) { next unless -d $p; exit 1 }
        open(my $args, "<", "$p/cmdline") or do { next unless -d $p; exit 1 };
        local $/;
        for my $arg (split /\0/, <$args> // "") {
          next unless $arg =~ m{^/};
          print $mode eq "cwd" ? "$p\t$arg\0" : "$arg\0";
        }
        next;
      }
      if ($mode eq "cwd") { print "$p\t$cwd\0"; next }
      print "$cwd\0";
      opendir(my $fds, "$p/fd") or do { next unless $owned && -d $p; exit 1 };
      while (my $fd = readdir($fds)) {
        next unless $fd =~ /^\d+$/;
        my $path = readlink("$p/fd/$fd");
        if (defined $path) { print "$path\0"; next }
        next if $!{ENOENT} || !$owned;
        exit 1;
      }
    }
  ' "$1" "$2"
}

holders_proc_targets_z() {
  if [[ "$1" == /proc ]] && command -v perl >/dev/null 2>&1; then
    holders_live_targets_z "$1" all
    return
  fi
  (
    shopt -s nullglob
    local p
    for p in "$1"/[0-9]*; do
      [[ -L "$p/cwd" && (! -d "$p/fd" || (-r "$p/fd" && -x "$p/fd")) ]] || exit 1
    done
    local -a entries=("$1"/[0-9]*/cwd "$1"/[0-9]*/fd/*)
    ((${#entries[@]} > 0)) || exit 1
    if $2; then
      find "${entries[@]}" -maxdepth 0 -type l -printf '%l\0' 2>/dev/null
    else
      local e link_target
      for e in "${entries[@]}"; do
        link_target="$(readlink -- "$e" 2>/dev/null)" || exit 1
        printf '%s\0' "$link_target"
      done
    fi
  )
}

holders_proc_snapshot() {
  mapfile -d '' -t HOLDER_TARGETS < <(holders_proc_targets_z "$1" "$2") || return 2
  wait "$!" && ((${#HOLDER_TARGETS[@]} > 0)) || return 2
}

holders_proc_hold() {
  local target
  holders_proc_snapshot "$2" "$3" || return 2
  for target in "${HOLDER_TARGETS[@]}"; do
    [[ "$target" == "$1" || "$target" == "$1"/* ]] && return 0
  done
  return 1
}

# shellcheck disable=SC2016 # PowerShell variables, not shell expansions
HOLDERS_WIN_QUERY='$ErrorActionPreference = "Stop"; [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); Get-CimInstance Win32_Process | ForEach-Object { $_.ExecutablePath; $_.CommandLine }'

holders_win_listing() {
  local line listing
  listing="$("$@" powershell.exe -NoProfile -NonInteractive -Command "$HOLDERS_WIN_QUERY" 2>/dev/null)" || return 1
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    line="${line,,}"
    printf '%s\n' "${line//\//\\}"
  done <<<"$listing"
}

holders_win_names() {
  local w
  w="$(cygpath -m -l -- "$2" 2>/dev/null)" || return 0
  w="${w,,}"
  w="${w//\//\\}"
  [[ "$1"$'\n' == *"$w"[\\\"\'\ $'\n']* ]]
}
