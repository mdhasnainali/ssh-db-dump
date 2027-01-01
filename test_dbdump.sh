#!/usr/bin/env bash
# Offline check with a fake ssh: good dumps are kept, bad dumps are not, and a new engine file works.
set -euo pipefail

test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
project_dir="$(dirname "$(realpath "$0")")"
cp -r "$project_dir/dbdump" "$project_dir/engines" "$test_dir/"
cat >"$test_dir/.env" <<'CONFIG'
MY_BOX_SSH=fake
MY_BOX_CONTAINER=fake
TOY_SSH=fake
TOY_CONTAINER=fake
TOY_ENGINE=toydb
BAD_SSH=fake
BAD_ENGINE=missing
CONFIG
cat >"$test_dir/engines/toydb.sh" <<'ENGINE'
engine_port=1
engine_client=sh
engine_extension=bin
engine_end_marker=""
engine_container_database='echo toys'
engine_container_dump='toy_dump "$1" "$2"'
ENGINE
mkdir "$test_dir/bin" "$test_dir/out"
cat >"$test_dir/bin/ssh" <<'STUB'
#!/bin/sh
case "$*" in *pg_dump* | *toy_dump*) echo "$FAKE_OUTPUT"; exit "$FAKE_STATUS" ;; *"docker exec"*) echo my/db ;; esac
STUB
chmod +x "$test_dir/bin/ssh"
export PATH="$test_dir/bin:$PATH"
cd "$test_dir/out"

complete='-- PostgreSQL database dump complete'
! FAKE_OUTPUT="$complete" FAKE_STATUS=1 ../dbdump my-box &>/dev/null
! FAKE_OUTPUT='half a dump' FAKE_STATUS=0 ../dbdump my-box &>/dev/null
! FAKE_OUTPUT='' FAKE_STATUS=1 ../dbdump toy &>/dev/null
! ../dbdump unknown &>/dev/null
! ../dbdump bad &>/dev/null
[[ -z $(command ls -A) ]] || { echo "FAIL: a bad dump was kept"; exit 1; }
FAKE_OUTPUT="$complete" FAKE_STATUS=0 ../dbdump my-box &>/dev/null
dump_file="$(command ls)"
grep -qe "$complete" "$dump_file"
name_pattern='^my-box_postgres_my-db_dbdump_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}_([0-9a-f]{8})\.sql$'
[[ $dump_file =~ $name_pattern ]] || { echo "FAIL: bad file name $dump_file"; exit 1; }
[[ $({ sha256sum 2>/dev/null || shasum -a 256; } <"$dump_file") == "${BASH_REMATCH[1]}"* ]] ||
  { echo "FAIL: wrong hash in the file name"; exit 1; }
FAKE_OUTPUT='toy data' FAKE_STATUS=0 ../dbdump toy &>/dev/null
grep -qx 'toy data' toy_toydb_my-db_dbdump_*.bin
echo "ok"
