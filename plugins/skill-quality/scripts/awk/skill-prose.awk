NR == 1 && /^---[ \t]*$/ { fm = 1; next }
fm { if (/^---[ \t]*$/) fm = 0; next }
fence_line() { next }
fence { next }
{ print }
