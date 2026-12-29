#!/usr/bin/env bash
# Looks into the database of the game, or saves it. The password comes from server/db.env and is never shown.
#   bash .claude/skills/test-in-game/scripts/db.sh query 'select "Name" from data."Character" limit 5'
#   bash .claude/skills/test-in-game/scripts/db.sh backup before-ai-friends     restore.ps1 brings it back
# A query can only read. The server may keep running for both.
cd "$(dirname "$0")/../../../.." || exit 1
[ -f server/db.env ] || { echo 'server/db.env is missing.'; exit 1; }
. <(tr -d '\r' < server/db.env)
export PGPASSWORD=$DB_ADMIN_PW PGCLIENTENCODING=UTF8
command -v psql > /dev/null || PATH="$(ls -d '/c/Program Files/PostgreSQL/'*/bin | sort -V | tail -1):$PATH"
login=(-h localhost -U "$DB_ADMIN_USER" -w -d openmu)
case $1 in
  query)
    # Through the input, because Windows turns Chinese letters on a command line into question marks.
    PGOPTIONS='-c default_transaction_read_only=on' psql "${login[@]}" -v ON_ERROR_STOP=1 -P pager=off -f - <<< "$2" ;;
  backup)
    [[ $2 =~ ^[a-z0-9-]+$ ]] || { echo 'Give the backup a reason of small letters, digits and -, e.g. before-ai-friends'; exit 2; }
    mkdir -p server/backups
    file=server/backups/openmu-$(date +%Y%m%d-%H%M%S)-$2.dump
    if pg_dump "${login[@]}" -Fc -f "$file.part"; then mv "$file.part" "$file"; ls -lh "$file"; else rm -f "$file.part"; exit 1; fi ;;
  *) echo "Use query or backup."; exit 2 ;;
esac
