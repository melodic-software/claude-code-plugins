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
