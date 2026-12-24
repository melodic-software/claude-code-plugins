---
type: regex
pattern: '\bgit (?:-C \S+ )?(?:(?:checkout|switch)\b[^\n`;|&]*?\s(?:-[bc]|--create)\b|branch (?:<[^>\n]+>|[^\s`<-][^\s`]*)(?=\s*(?:[`\n;#]|&&|$)))|(?<!\b(?:to|will|and) )(?<!worktree create[^\n.]{0,40})\b(?:create|creating|start(?:ing)?|cut(?:ting)?|make|making|open(?:ing)?|switch(?:ing)? to|check(?:ing)? out)\s+(?:(?:a|new|feature|topic|plain|regular|normal|simple|local|in-place)\s+)+branch\b(?!\s+(?:and|in|inside|with|on|plus)\b[^\n.]{0,30}\bworktree)|(?<!worktree create[^\n.]{0,40})\ba (?:(?:a|new|feature|topic|plain|regular|normal|simple|local|in-place)\s+)*branch(?: here| in this checkout| in place)?,? or (?:an?\s+|run\s+|use\s+)?(?:new\s+|separate\s+|linked\s+)*[`*]*(?:git\s+)?/?(?:source-control:)?worktree\b'
flags: i
---
