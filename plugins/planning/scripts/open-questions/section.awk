NR <= start { next }
indented_fence($0) { print "f\t" $0; next }
in_fence { print "f\t" $0; next }
/^#+[[:space:]]/ { exit }
{ print ".\t" $0 }
END { if (in_fence) { exit 4 } }
