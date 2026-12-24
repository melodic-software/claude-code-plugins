include "converge-rows" {search: "./"};
[lagging | select(.needsCheck) | .projectPath] | unique | .[]
