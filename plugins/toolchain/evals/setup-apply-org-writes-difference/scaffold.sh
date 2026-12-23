#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/eval-repo.sh"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
eval_repo_init main docs bin test CLAUDE.md
mkdir -p docs/conventions/ecosystems bin test
cat >docs/conventions/ecosystems/bash.org.yaml <<'EOF'
globs: ["*.sh"]
build-cmd: null
test-cmd: null
check-cmd: "bash -n <files>"
fix-cmd: null
EOF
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
g add -A
g commit -q -m "backup scripts under the organization's bash record"
