include "declared-tier" {search: "./"};

[ .findings[]
  | select(declares_not_found)
  | select((searched_slots | max) == 0)
] | length == 0
