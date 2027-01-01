#!/usr/bin/env bash
# Offline check with a fake ssh: a full dump is kept, a cut or failed dump is not.
set -euo pipefail

test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
cp "$(dirname "$(realpath "$0")")/dbdump" "$test_dir/"
printf 'MY_BOX_SSH=fake\nMY_BOX_CONTAINER=fake\n' >"$test_dir/.env"
mkdir "$test_dir/bin" "$test_dir/out"
cat >"$test_dir/bin/ssh" <<'STUB'
#!/bin/sh
case "$*" in *pg_dump*) echo "$FAKE_OUTPUT"; exit "$FAKE_STATUS" ;; *"docker exec"*) echo my/db ;; esac
STUB
chmod +x "$test_dir/bin/ssh"
export PATH="$test_dir/bin:$PATH"
cd "$test_dir/out"

complete='-- PostgreSQL database dump complete'
! FAKE_OUTPUT="$complete" FAKE_STATUS=1 ../dbdump my-box &>/dev/null
! FAKE_OUTPUT='half a dump' FAKE_STATUS=0 ../dbdump my-box &>/dev/null
! ../dbdump unknown &>/dev/null
[[ -z $(command ls -A) ]] || { echo "FAIL: a bad dump was kept"; exit 1; }
FAKE_OUTPUT="$complete" FAKE_STATUS=0 ../dbdump my-box &>/dev/null
dump_file="$(command ls)"
grep -qe "$complete" "$dump_file"
name_pattern='^my-box_my-db_dbdump_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}_([0-9a-f]{8})\.sql$'
[[ $dump_file =~ $name_pattern ]] || { echo "FAIL: bad file name $dump_file"; exit 1; }
[[ $({ sha256sum 2>/dev/null || shasum -a 256; } <"$dump_file") == "${BASH_REMATCH[1]}"* ]] ||
  { echo "FAIL: wrong hash in the file name"; exit 1; }
echo "ok"
