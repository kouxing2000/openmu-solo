#!/usr/bin/env bash
# Compares the settings (all tables of "config") of this installation with the ones of another: a fresh one, or one which was
# updated from an old save. It only reads. Both are reached with their server/db.env. Ids are left out, they are always new.
#   bash .claude/skills/before-commit/scripts/compare-config.sh /c/mu-test/openmu-solo
# It names the tables with different rows and keeps the rows in a folder. The times of the installation always differ.
[ -f "$1/server/db.env" ] || { echo "Say which installation: compare-config.sh <folder with server/db.env>"; exit 2; }
other=$(cd "$1" && pwd)
cd "$(dirname "$0")/../../../.." || exit 1
here=$PWD
psql=$(ls -d "/c/Program Files/PostgreSQL/"*/bin/psql.exe 2>/dev/null | sort -V | tail -1)
[ -n "$psql" ] || { echo "PostgreSQL was not found."; exit 1; }
out=$(mktemp -d)
sql() { # installation, arguments of psql
  ( cd "$1" && . "$here/.claude/skills/test-in-game/scripts/db-env.sh"
    host=${DB_HOST:-localhost}; port=5432
    case $host in *:*) port=${host##*:}; host=${host%:*} ;; esac
    PGCLIENTENCODING=UTF8 PGPASSWORD=$DB_ADMIN_PW "$psql" -h "$host" -p "$port" -U "$DB_ADMIN_USER" -d openmu -w -q -At "${@:2}" ) | tr -d '\r'
}
# One query for each table. Long texts are shown by their beginning and a checksum without the spaces.
sql "$here" > "$out/all.sql" <<'SQL'
select format('\echo ##%s', table_name) || E'\n' || format('select concat_ws(''|''%s) from config.%I x order by 1;', string_agg(', ' || case
    when data_type = 'bytea' then format('coalesce(md5(x.%I), '''')', column_name)
    when data_type = 'text' then format('coalesce(left(regexp_replace(x.%1$I, ''\s+'', '' '', ''g''), 60) || '' '' || md5(regexp_replace(x.%1$I, ''\s'', '''', ''g'')), '''')', column_name)
    else format('coalesce(x.%I::text, '''')', column_name) end, '' order by ordinal_position), table_name)
from information_schema.columns join information_schema.tables using (table_schema, table_name)
where table_schema = 'config' and table_type = 'BASE TABLE' and data_type <> 'uuid' group by table_name order by table_name
SQL
for side in here other; do
  mkdir "$out/$side"
  ( cd "$out/$side" && sql "${!side}" < "$out/all.sql" | awk '/^##/ { close(f); f = substr($0, 3); printf "" > f; next } { print > f }' ) &
done
wait
count=0; different=0
for file in "$out"/here/*; do
  table=${file##*/}; count=$((count + 1))
  for side in here other; do LC_ALL=C sort -o "$out/$side/$table" "$out/$side/$table"; done
  cmp -s "$file" "$out/other/$table" && continue
  different=$((different + 1))
  echo "$table: only here $(LC_ALL=C comm -23 "$file" "$out/other/$table" | wc -l), only there $(LC_ALL=C comm -13 "$file" "$out/other/$table" | wc -l)"
done
[ $count -gt 0 ] || { echo "No tables were read."; exit 1; }
echo "$different of $count tables are different. The rows are in $out"
