#!/usr/bin/env bash
# Offline check with a fake ssh: good dumps are kept, bad dumps are not,
# a new engine file works, and --add writes a correct .env block.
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
rm ./*

for tag in my_box MY-BOX MY_BOX; do FAKE_OUTPUT="$complete" FAKE_STATUS=0 ../dbdump "$tag" &>/dev/null; rm my-box_postgres_*; done

# Fake gum: each question takes the next line of the answers file.
real_gum="$(command -v gum)"
cat >"$test_dir/bin/gum" <<STUB
#!/bin/sh
case "\$1" in input | choose) head -n 1 "$test_dir/answers"; sed -i.old 1d "$test_dir/answers" ;; *) exec "$real_gum" "\$@" ;; esac
STUB
chmod +x "$test_dir/bin/gum"
password="it's \$HOME #1 \`x\` \"q\""
printf '%s\n' New_Shop postgres box Host db.example 5433 shop app "$password" >"$test_dir/answers"
../dbdump --add >/dev/null
[[ $(source ../.env && echo "$NEW_SHOP_SSH $NEW_SHOP_DB_PORT $NEW_SHOP_DB_PASSWORD") == "box 5433 $password" ]] ||
  { echo "FAIL: --add wrote a wrong block"; exit 1; }
echo new-shop >"$test_dir/answers"
! ../dbdump --add &>/dev/null
[[ $(grep -c '^NEW_SHOP_SSH=' ../.env) == 1 ]] || { echo "FAIL: --add wrote the same tag twice"; exit 1; }

echo 'PROD-EU_SSH=secret' >>../.env
message="$(../dbdump my-box 2>&1 || true)"
[[ $message == *"bad name in .env: PROD-EU_SSH"* && $message != *secret* ]] ||
  { echo "FAIL: no clear message for a hyphen in .env"; exit 1; }
echo "ok"
