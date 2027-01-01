#!/usr/bin/env bash
# Compares what the client writes about items with what they do on the server: damage, defense, wings, requirements, classes,
# excellent, harmony, socket and level 380 options, ancient sets, potions, scrolls, seals, pets and rings.
#   bash .claude/skills/test-in-game/scripts/effects/compare.sh
#   DATABASE=openmu_trial bash .../compare.sh    with another database, e.g. a trial copy from restore.ps1
# Each topic says "ok" or "NOT OK", and the exit code is 0 or 1. It changes nothing, and the server may run.
# It reads the Chinese texts of potions, seals, pets and rings by keywords ("topics" in compare.js), so a new wording needs a new one.
# It doesn't see a harmony or socket option which raises something else than its text says, and nothing without a number.
# It takes less than a minute, and needs the Release build of the server, the database and node.
cd "$(dirname "$0")/../../../../.." || exit 1
root=$(cygpath -m "$PWD")
here=$root/.claude/skills/test-in-game/scripts/effects
server=$root/OpenMU/src/Startup/bin/Release
work=$(cygpath -m "${TMPDIR:-/tmp}")/qiji-effects
program=$work/tool/bin/Release/net10.0
[ -f "$server/MUnique.OpenMU.GameLogic.dll" ] || { echo 'Build the server first, as Release.'; exit 1; }
mkdir -p "$work/tool" && rm -f "$work/server.jsonl"
cp "$here/Program.cs" "$work/tool/" && cp "$here/../prices/prices.csproj" "$work/tool/effects.csproj" || exit 1
dotnet build "$work/tool" -c Release -v q -nologo "-p:Bin=$server/" > "$work/server.log" 2>&1 || { grep -m5 error "$work/server.log"; exit 1; }
cp -u "$server"/*.dll "$program/" || exit 1
. .claude/skills/test-in-game/scripts/db-env.sh
# The copy has the passwords of the database in it, so it doesn't stay.
trap 'rm -f "$work/connection.xml"' EXIT
sed "s/Database=openmu;/Database=${DATABASE:-openmu};/" "$server/ConnectionSettings.xml" > "$work/connection.xml"
(cd "$program" && dotnet effects.dll "$work/connection.xml" "$work/server.jsonl") > "$work/server.log" 2>&1 || { tail -5 "$work/server.log"; exit 1; }
node "$here/compare.js" "$root" "$work"
