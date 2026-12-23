---
bump: patch
---

### Changed

- Course, page and video digests keep more of what they read: `build-course-json.js` fills in the course it was given, lessons of an hour or more keep their length, course downloads and video attachments that share a file name each get their own file, frame times are the measured ones, configured skip titles, frame intervals and player timeouts apply everywhere, harvested links and repositories are no longer dropped as duplicates of others, and a recovered watch keeps its targets and research setting.
- `download-resources.js` records which link each file came from in `download-sources.json`, so a rerun after new lessons were added keeps the files it has and downloads the new ones. `promotion-map.json` and `key-frames-manifest.md` no longer list a frame that was deleted as a duplicate.
- Automated Teachable login opens the school's email and password page when the login address leads to the one-time code page. On Windows, `download-resources.js` replaces characters that Windows reserves in file names, such as `:` and `?`, with `-`.
