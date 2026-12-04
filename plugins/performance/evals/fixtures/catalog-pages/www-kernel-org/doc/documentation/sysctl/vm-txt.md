# Fixture page for https://www.kernel.org/doc/Documentation/sysctl/vm.txt

- Linux only: warm both arms, or drop the page cache before each cold run (sync, then write 3 to `/proc/sys/vm/drop_caches` in hyperfine's `-p`); the kernel says this is for testing and itself costs I/O and CPU. Windows and macOS equivalents were not researched
