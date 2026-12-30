#!/usr/bin/env bash
# Compares every price which the client shows with what the server charges or pays: at the merchants, for selling, for
# worn items and for repairing. The client calculates its prices itself, so both have to follow the same rules.
#   bash .claude/skills/test-in-game/scripts/prices/compare.sh [folder with the items of the client, else MuMain/Data/Items]
#   DATABASE=openmu_trial bash .../compare.sh    with the prices of another database, e.g. of a trial copy from restore.ps1
# The last lines say "ok" or "NOT OK", and the exit code is 0 or 1. It changes nothing, and the server may run.
# It takes about a minute, and needs the Release build of the server, the database, node, and MuMainSrc with its compiler.
cd "$(dirname "$0")/../../../../.." || exit 1
root=$(cygpath -m "$PWD")
here=$root/.claude/skills/test-in-game/scripts/prices
server=$root/OpenMU/src/Startup/bin/Release
items=$(cygpath -m "$(realpath "${1:-MuMain/Data/Items}")")
work=$(cygpath -m "${TMPDIR:-/tmp}")/qiji-prices
[ -f "$server/MUnique.OpenMU.GameLogic.dll" ] || { echo 'Build the server first, as Release.'; exit 1; }
mkdir -p "$work/tool" && rm -f "$work/server.jsonl" "$work/client.exe"

# The prices of the server, from its own code and database.
server_prices() {
  cp "$here/Program.cs" "$here/prices.csproj" "$work/tool/" || return 1
  dotnet build "$work/tool" -c Release -v q -nologo "-p:Bin=$server/" > "$work/server.log" 2>&1 || { grep -m5 error "$work/server.log"; return 1; }
  local program=$work/tool/bin/Release/net10.0
  cp -u "$server"/*.dll "$program/" || return 1
  set -a; . <(tr -d '\r' < server/db.env); set +a
  # The copy has the passwords of the database in it, so it doesn't stay.
  sed "s/Database=openmu;/Database=${DATABASE:-openmu};/" "$server/ConnectionSettings.xml" > "$work/connection.xml"
  (cd "$program" && dotnet prices.dll "$work/connection.xml" "$work/server.jsonl") > "$work/server.log" 2>&1
  local result=$?
  rm -f "$work/connection.xml"
  [ $result -eq 0 ] || { tail -5 "$work/server.log"; return 1; }
}

# The prices of the client: its own functions, cut out of the source, in a small program.
client_prices() {
  node "$here/make-client.js" "$root" "$work" || return 1
  (cd "$work" && MSYS_NO_PATHCONV=1 cmd /c "$(cygpath -w "$root/tools/zh-client/build-env.cmd")" cl /nologo /std:c++20 /utf-8 /EHsc /O1 /W0 /DUNICODE /D_UNICODE "/I$root/MuMainSrc/src/source" client.cpp /Fe:client.exe) > "$work/client.log" 2>&1 \
    || { grep -m5 error "$work/client.log" || tail -5 "$work/client.log"; return 1; }
}

server_prices & first=$!
client_prices & second=$!
wait $first; a=$?
wait $second; b=$?
[ $a -eq 0 ] || echo 'The prices of the server could not be calculated.'
[ $b -eq 0 ] || echo 'The prices of the client could not be calculated.'
[ $a -eq 0 ] && [ $b -eq 0 ] || exit 1
node "$here/compare.js" "$root" "$work" "$items"
