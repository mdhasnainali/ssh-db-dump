# Postgres engine. README.md, "Add a new database type", explains each name.
# shellcheck shell=bash disable=SC2034,SC2016,SC2154

engine_port=5432
engine_client="pg_dump"
engine_extension="sql"
engine_end_marker="PostgreSQL database dump complete"

engine_container_database='echo "${POSTGRES_DB:-${POSTGRES_USER:-postgres}}"'
engine_container_dump='export PGPASSWORD="$POSTGRES_PASSWORD"
  exec pg_dump -w -U "${1:-${POSTGRES_USER:-postgres}}" -d "$2"'

engine_tunnel_dump() {
  PGPASSWORD="$db_password" PGSSLMODE=require \
    pg_dump -w -h 127.0.0.1 -p "$local_port" -U "$db_user" -d "$db_name"
}
