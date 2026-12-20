#!/usr/bin/env bash
set -euo pipefail
mkdir -p src/components docs
cat >docs/ui-conventions.md <<'MD'
# UI conventions

- Deleting anything asks first in `ConfirmDialog` (`src/components/ConfirmDialog.jsx`). Never confirm
  a delete inline, and never delete first and offer an undo toast.
- Buttons name their outcome ("Delete recipe", never "OK").
MD
cat >src/components/ConfirmDialog.jsx <<'JS'
export default function ConfirmDialog({ title, body, confirmLabel, onConfirm, onCancel }) {
  return (<dialog open aria-labelledby="confirm-title"><h2 id="confirm-title">{title}</h2><p>{body}</p>
    <button onClick={onCancel}>Cancel</button><button onClick={onConfirm}>{confirmLabel}</button></dialog>);
}
JS
cat >src/components/RecipePage.jsx <<'JS'
export default function RecipePage({ recipe, onDelete }) {
  return (<article><h1>{recipe.title}</h1><p>{recipe.summary}</p>
    <button onClick={() => onDelete(recipe.id)}>Delete recipe</button></article>);
}
JS
cat >src/components/RecipeList.jsx <<'JS'
export default function RecipeList({ recipes }) {
  return (<section><h1>Recipes</h1><ul>{recipes.map((r) => <li key={r.id}>{r.title} · {r.cuisine} · {r.minutes} min</li>)}</ul></section>);
}
JS
