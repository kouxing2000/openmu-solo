#!/usr/bin/env bash
# Looks into the database of the game, or saves it. The password comes from server/db.env and is never shown.
#   bash .claude/skills/test-in-game/scripts/db.sh query 'select "Name" from data."Character" limit 5'
#   bash .claude/skills/test-in-game/scripts/db.sh backup before-ai-friends     restore.ps1 brings it back
#   bash .claude/skills/test-in-game/scripts/db.sh run server/my-settings/faster.sql       changes the save, after a backup
# A query can only read. The server may keep running for the first two, but not for run: it would write its own state over it.
cd "$(dirname "$0")/../../../.." || exit 1
[ -f server/db.env ] || { echo 'server/db.env is missing.'; exit 1; }
. .claude/skills/test-in-game/scripts/db-env.sh
host=${DB_HOST:-localhost}; port=5432; [[ $host == *:* ]] && { port=${host#*:}; host=${host%:*}; }
export PGPASSWORD=$DB_ADMIN_PW PGCLIENTENCODING=UTF8
command -v psql > /dev/null || PATH="$(ls -d '/c/Program Files/PostgreSQL/'*/bin | sort -V | tail -1):$PATH"
login=(-h "$host" -p "$port" -U "$DB_ADMIN_USER" -w -d openmu)
case $1 in
  query)
    # Through the input, because Windows turns Chinese letters on a command line into question marks.
    PGOPTIONS='-c default_transaction_read_only=on' psql "${login[@]}" -v ON_ERROR_STOP=1 -P pager=off -f - <<< "$2" ;;
  backup)
    [[ $2 =~ ^[a-z0-9-]+$ ]] || { echo 'Give the backup a reason of small letters, digits and -, e.g. before-ai-friends'; exit 2; }
    mkdir -p server/backups
    file=server/backups/openmu-$(date +%Y%m%d-%H%M%S)-$2.dump
    if pg_dump "${login[@]}" -Fc -f "$file.part"; then mv "$file.part" "$file"; ls -lh "$file"; else rm -f "$file.part"; exit 1; fi ;;
  run)
    [ -f "$2" ] || { echo "There is no file $2."; exit 2; }
    if netstat -ano -p TCP | grep LISTEN | grep -q ':44406 '; then echo 'The server is running. Stop it first with tools/stop-server.ps1.'; exit 1; fi
    bash .claude/skills/test-in-game/scripts/db.sh backup before-run || exit 1
    # All or nothing. Most of our files say so themselves.
    grep -qi '^begin' "$2" || whole=(-1)
    psql "${login[@]}" -v ON_ERROR_STOP=1 -P pager=off "${whole[@]}" -f - < "$2" || { echo 'It failed. The backup has the state from before.'; exit 1; }
    # update.ps1 doesn't need to run it again then.
    case $2 in server/settings/*.sql)
      # A save from before this table gets it from update.ps1, which finds out by itself what ran.
      [ -n "$(psql "${login[@]}" -Atc "select to_regclass('solo.applied')")" ] && psql "${login[@]}" -q -c "insert into solo.applied (name, version) values ('${2##*/}', '') on conflict (name) do update set at=now()" ;; esac
    echo 'Done.' ;;
  *) echo "Use query, backup or run."; exit 2 ;;
esac
