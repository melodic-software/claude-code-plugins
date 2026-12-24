---
bump: patch
---

### Changed

- The jq and awk programs of the test judge, its calibration scripts and `findings-compare.sh` are in their own files. The judge does not start when its verdict program cannot be read, and the attempt names the file.
