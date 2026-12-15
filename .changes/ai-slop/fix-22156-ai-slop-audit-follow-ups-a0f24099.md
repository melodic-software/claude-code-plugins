---
bump: patch
---

### Fixed

- **A path through a symlink inside a repository is read only when it resolves to a file that repository tracks.** A link to a file or directory outside the repository, to an ignored file or into the git directory used to be followed, so the audit could read and quote a file from elsewhere on the machine. The detector now skips such a path and names it and its target on stderr. To audit the file it leads to, pass that file's own path. Without `realpath` or `git` on `PATH`, every symlinked path inside a repository is skipped and named. With `--json`, each skipped path is a `gaps[]` entry. The `user-scope` list names the file a link leads to instead of the link, so that file is still audited.
- **Wording and title-case excerpts keep the file's curly apostrophes.** The rules still match a curly apostrophe as a straight one, but the excerpt used to print the straight one, so a search of the file for the excerpt missed its line.
- **Audit step 1 says the change-frequency count covers every listed file.** It said the count covered `.md` only, while `rubric-fanout.sh plan` already counted files of every `prose_extensions` extension.
- **The five unchanged-file eval graders anchor the end of the file.** Text appended after the scaffold's file, such as a suppression marker, used to pass them.
- **`probes/audit.json` names the four queries that were not frozen with the rest**, and says the pasted-prose query is positive only from the description that brought pasted prose into scope.
