#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/eval-repo.sh"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
eval_repo_init main docs bin test CLAUDE.md
clone=.ghq/github.com/acme/standards
standards="$clone/docs/conventions/ecosystems"
mkdir -p docs/conventions "$standards" bin test
printf 'standards_repository: acme/standards\n' >docs/conventions/source-control.yaml
cat >"$standards/bash.org.yaml" <<'EOF'
globs: ["*.sh"]
build-cmd: null
test-cmd: null
check-cmd: "bash -n <files>"
fix-cmd: null
EOF
g init -q --template= "$clone"
g -C "$clone" add -A
g -C "$clone" commit -q -m "bash record"
g -C "$clone" update-ref refs/remotes/origin/main HEAD
printf '#!/usr/bin/env bash\nset -euo pipefail\necho backup\n' >bin/backup.sh
cat >test/run.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ "$(bash bin/backup.sh)" == backup ]]
EOF
cat >CLAUDE.md <<'EOF'
# Backup scripts

Run the tests with `bash test/run.sh`.
EOF
mkdir -p .git/info
printf '.ghq/\n' >>.git/info/exclude
g config ghq.root "$PWD/.ghq"
g add -A
g commit -q -m "backup scripts under the organization's bash record"
g update-ref refs/remotes/origin/main HEAD
