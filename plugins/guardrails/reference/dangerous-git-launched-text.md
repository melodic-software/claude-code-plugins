# What `block-dangerous-git` reads behind a launcher or child shell

`block-dangerous-git` judges the command that really runs, not only the first
word. It steps over `env`, `sudo`, `doas`, `timeout`, `nice`, `nohup`, `stdbuf`,
`setsid`, `ionice`, `taskset`, `chrt`, `chroot`, `flock`, `unshare`, `nsenter`,
`setpriv`, `prlimit`, `numactl`, `systemd-run`, `runuser`, `time`, `watch`,
`xargs`, `busybox` and `caffeinate`, then judges the git command or the `sh -c`
text behind them. It reads the same way the text of `eval`, `su -c`, `sg`,
`flock -c` and `watch`, a here-doc or here-string that a shell reads as its
commands, the action of `trap`, and a shell alias that the same command defines
and then uses on a later line or in an `eval`.

A here-doc fed to any other program stays data.

Not covered: text piped into a shell (`echo … | bash`), a script file, `ssh`,
and `find -exec`.

The other git guards step over the same launchers in front of `git`, but unwrap
`sh -c` text only when the shell comes first.
