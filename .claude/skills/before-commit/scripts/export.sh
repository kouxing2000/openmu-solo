#!/usr/bin/env bash
# Writes what somebody would download from GitHub as a ZIP file if everything here were pushed now, also what isn't
# committed yet: export.sh <folder>. Files of the same name there are replaced, the others stay.
#   bash .claude/skills/before-commit/scripts/export.sh /c/mu-test/openmu-solo
[ -n "$1" ] || { echo "Say where to: export.sh <folder>"; exit 2; }
mkdir -p "$1" && target=$(cd "$1" && pwd) || exit 1
cd "$(dirname "$0")/../../../.." || exit 1
# A list of its own, so that nothing is added to the next commit.
export GIT_INDEX_FILE=$(mktemp -u)
git read-tree HEAD && git -c core.safecrlf=false add -A && tree=$(git write-tree)
rm -f "$GIT_INDEX_FILE"
unset GIT_INDEX_FILE
[ -n "$tree" ] && git archive "$tree" | tar -x -C "$target" && echo "exported $tree to $target"
