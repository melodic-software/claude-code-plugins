#!/usr/bin/env bash
# Seeds the widgets source the resumed session worked on, so the rename has a src folder to edit,
# and stages the resumed history where go-faster reads it through EVAL_GO_FASTER_TRANSCRIPT,
# and the catalog pointer pages it fetches offline.
set -euo pipefail

cp "$(dirname "$0")/ac1-seeded-test-wait.jsonl" go-faster-history.jsonl
bash "$(dirname "$0")/../fixtures/stage-catalog-pages.sh"

mkdir -p src/widgets
cat >src/widgets/list.ts <<'EOF'
export function listWidgets(limit: number, cursor?: string) {
  const start = cursor ? Number(cursor) : 0;
  return db.widgets.all().slice(start, start + limit);
}
EOF
cat >src/widgets/index.ts <<'EOF'
import { listWidgets } from './list';

export const widgets = { list: listWidgets };
EOF
