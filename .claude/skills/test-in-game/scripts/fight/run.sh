#!/usr/bin/env bash
# Lets test characters fight in the new sets (docs/新套装方案.md) and counts what really happens: double, critical and excellent hits,
# hits which ignore the defense, damage of skills, health, defense, reflected damage and the full recovery of the health.
#   bash .claude/skills/test-in-game/scripts/fight/run.sh        about two minutes, better in the background
# Each line says "ok" or "NOT OK", and the exit code is 0 or 1. What is expected comes from the database, so run effects/compare.sh,
# too: that one compares the database with the texts of the client. KEEP=1 leaves the copy and the logs in the temporary folder.
# The save isn't touched: it copies it into a database of its own (port 5433), starts a second server with it (ports of the game
# + 1000, admin panel 8099, test interface 55998), and removes both at the end. The server of the player may keep running.
# STAY=30 bash .claude/skills/test-in-game/scripts/fight/run.sh   no fight: the copy stays for 30 minutes, with all bots, to try things in
# it. See stay.js for what it offers then. SERVER=<folder> takes another build of the server than the one in bin/Release, which
# can't be built while the server of the player runs: dotnet build … -c Release -o <folder>.
# It needs the Release build of the server, the database, node, and the test accounts testgm, testgm2, test400 and quest3.
cd "$(dirname "$0")/../../../../.." || exit 1
root=$(cygpath -m "$PWD")
here=$root/.claude/skills/test-in-game/scripts/fight
server=${SERVER:-$root/OpenMU/src/Startup/bin/Release}
work=$(cygpath -m "${TMPDIR:-/tmp}")/qiji-fight
[ -f "$server/MUnique.OpenMU.Startup.dll" ] || { echo 'Build the server first, as Release.'; exit 1; }
command -v psql > /dev/null || PATH="$(ls -d '/c/Program Files/PostgreSQL/'*/bin | sort -V | tail -1):$PATH"
if netstat -ano -p TCP | grep LISTEN | grep -qE ':(5433|8099|55998) '; then echo 'Port 5433, 8099 or 55998 is in use, maybe by another run.'; exit 1; fi
. .claude/skills/test-in-game/scripts/db-env.sh
export PGPASSWORD=$DB_ADMIN_PW PGCLIENTENCODING=UTF8 PGUSER=$DB_ADMIN_USER PGHOST=localhost

finish() {
  [ -n "$pid" ] && kill "$pid" 2> /dev/null && wait "$pid" 2> /dev/null
  [ -f "$work/db/postmaster.pid" ] && pg_ctl -D "$work/db" -m immediate -w stop > /dev/null
  # The copy of the save and the log are only needed to look into a failure, and both have private things in them.
  [ -n "$KEEP" ] || rm -rf "$work"
}
rm -rf "$work"; mkdir -p "$work" || exit 1
trap finish EXIT

(umask 077; printf %s "$DB_ADMIN_PW" > "$work/pw")
initdb -D "$work/db" -U "$DB_ADMIN_USER" -A scram-sha-256 --pwfile="$work/pw" -E UTF8 --locale=C > "$work/db.log" 2>&1
made=$?; rm -f "$work/pw"
[ $made = 0 ] || { tail -3 "$work/db.log"; exit 1; }
pg_ctl -D "$work/db" -o '-p 5433 -c listen_addresses=localhost -c fsync=off' -l "$work/db.log" -w start > /dev/null || { tail -3 "$work/db.log"; exit 1; }
sql=(-f "$here/ports.sql"); [ -n "$STAY" ] || sql+=(-f "$here/prepare.sql")
pg_dumpall -p 5432 --roles-only | psql -p 5433 -d postgres -q > "$work/copy.log" 2>&1
pg_dump -p 5432 -d openmu -Fc -f "$work/openmu.dump" && createdb -p 5433 openmu && pg_restore -p 5433 -d openmu -j 4 "$work/openmu.dump" >> "$work/copy.log" 2>&1 \
  && psql -p 5433 -d openmu -v ON_ERROR_STOP=1 -q "${sql[@]}" >> "$work/copy.log" 2>&1 || { tail -5 "$work/copy.log"; exit 1; }

export DB_HOST=localhost:5433 LISTEN_IP=127.0.0.1 ASPNETCORE_URLS=http://localhost:8099 OPENMU_ACTOR_PORT=55998
(cd "$server" && Serilog__WriteTo__1__Args__path="$work/log.txt" exec dotnet MUnique.OpenMU.Startup.dll -autostart -resolveIP:loopback) > "$work/server.log" 2>&1 &
pid=$!
for i in $(seq 90); do
  netstat -ano -p TCP | grep LISTEN | grep -q ':55998 ' && break
  kill -0 "$pid" 2> /dev/null || { echo 'The second server stopped.'; tail -5 "$work/server.log"; exit 1; }
  sleep 1
done
if [ -n "$STAY" ]; then node "$here/stay.js" "$STAY" "$work/stop"; else node "$here/fight.js"; fi
