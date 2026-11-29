#!/usr/bin/env bash
# Applies supabase/migrations to a throwaway local PostgreSQL that mimics
# Supabase's auth schema and roles, then runs every *_test.sql in this
# folder. Needs the PostgreSQL server binaries (apt install postgresql).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
BIN=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1)
[ -n "$BIN" ] || { echo "PostgreSQL server binaries not found"; exit 1; }
DIR=$(mktemp -d)
AS=()
if [ "$(id -u)" = 0 ]; then chown postgres "$DIR"; AS=(runuser -u postgres --); fi
"${AS[@]}" "$BIN/initdb" -D "$DIR/data" -A trust -U postgres >/dev/null
"${AS[@]}" "$BIN/pg_ctl" -D "$DIR/data" -l "$DIR/log" -w \
  -o "-k $DIR -p 54329 -c listen_addresses=''" start >/dev/null
stop() { "${AS[@]}" "$BIN/pg_ctl" -D "$DIR/data" -m immediate stop >/dev/null; rm -rf "$DIR"; }
trap stop EXIT
sql() { psql -h "$DIR" -p 54329 -U postgres -v ON_ERROR_STOP=1 -q -X "$@"; }
sql -f "$ROOT/supabase/tests/sql/supabase_stubs.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do sql -f "$f"; done
for f in "$ROOT"/supabase/tests/sql/*_test.sql; do
  echo "== $(basename "$f")"
  sql -f "$f"
done
echo "All SQL tests passed"
