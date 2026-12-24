indented_fence($0) { next }
in_fence { next }
/^- Restatement: / { sub(/\r$/, ""); print; exit }
