# shellcheck shell=bash
real_python="$(python3 -I -c 'import sys; sys.stdout.write(sys.executable)')" || exit 2

stub_python() {
  local file="$1" version="$2"
  cat >"$file" <<EOF
#!/bin/sh
[ "\$1" = -I ] && shift
if [ "\$1" = -c ]; then
  exec "$real_python" -I -c 'import sys; sys.version_info = ($version, 0); exec(sys.argv[1])' "\$2"
fi
echo "ran \${0##*/} \${1##*/} \$2"
EOF
  chmod +x "$file"
}
