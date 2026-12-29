#!/usr/bin/env bash
# Builds the tests of the server and runs them side by side, because one after the other takes several times longer.
#   bash .claude/skills/before-commit/scripts/run-tests.sh [bots] [web] [other]     nothing means all of them
# bots is everything of the server tests with "Bot" in its full name, other is what is neither bots nor web.
# JOBS=4 in front of it runs fewer at the same time. The exit code is 0 only if every part ran and nothing failed.
cd "$(dirname "$0")/../../../../OpenMU" || exit 1
export DOTNET_CLI_UI_LANGUAGE=en
main=tests/MUnique.OpenMU.Tests
web=tests/MUnique.OpenMU.Web.Tests
data=tests/MUnique.OpenMU.Persistence.Initialization.Tests
plugins=tests/MUnique.OpenMU.PlugIns.Tests
name=FullyQualifiedName
[ $# -eq 0 ] && set -- other bots web
for what in "$@"; do
  case $what in bots|web|other) ;; *) echo "Unknown: $what. Use bots, web or other."; exit 2 ;; esac
done

# The admin panel takes minutes to build, because each project of it goes through thousands of pictures. The projects
# which don't need it are "early": they are built first, and their tests run while the rest is built.
projects=() parts=() early_projects=() early_parts=() # a part is: title, project, filter
add() { parts+=("$1"$'\t'"$2"$'\t'"$3"); }
# Splits the tests of a project by their classes. The last part takes everything which no other part names, so that no
# test can be forgotten.
split() { # title, number of parts, project, filter for all parts, arguments of find for the files
  local title=$1 count=$2 project=$3 base=$4 names=() rest=$4 i=0 n file class
  shift 4
  for file in $(find "$project" "$@" -name '*.cs' -not -path '*/obj/*' -not -path '*/bin/*' -exec grep -l '\[Test' {} + | sort); do
    class=${file##*/} class=${class%.cs} # basename for hundreds of files takes most of a minute
    n=$((i++ % count))
    [ $n -eq $((count - 1)) ] && continue
    names[n]+="${names[n]:+|}$name~.$class."
    rest+="${rest:+&}$name!~.$class."
  done
  for n in "${!names[@]}"; do add "$title $((n + 1))" "$project" "${base:+$base&}(${names[n]})"; done
  add "$title $count" "$project" "$rest"
}
for what in "$@"; do
  case $what in
    bots)
      projects+=("$main")
      split bots 6 $main "$name~Bot" -name 'Bot*' ;;
    web)
      projects+=("$web")
      add 'web 1' $web "$name~.Web.Tests.Mcp."
      add 'web 2' $web "$name~.Web.Tests.AdminAuth."
      add 'web 3' $web "$name!~.Web.Tests.Mcp.&$name!~.Web.Tests.AdminAuth." ;;
    other)
      late=("${parts[@]}") parts=()
      for project in tests/*.Tests; do
        case $project in $main|$web|$data|$plugins) continue ;; esac
        early_projects+=("$project")
        title=${project#tests/MUnique.OpenMU.}
        add "${title%.Tests}" "$project" ''
      done
      early_projects+=("$data")
      split data 5 $data ''
      early_parts=("${parts[@]}") parts=("${late[@]}")
      projects+=("$main" "$plugins")
      add PlugIns $plugins ''
      split server 6 $main "$name!~Bot" -not -name 'Bot*' ;;
  esac
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
solution=$(cygpath -m "$PWD/src/MUnique.OpenMU.slnx" 2> /dev/null || echo "$PWD/src/MUnique.OpenMU.slnx")
# One build for several projects: they share most of the code, and it's compiled only once.
build() { # name, projects
  local filter=$work/$1.slnf list output
  shift
  list=$(printf '%s\n' "$@" | sort -u | sed -E 's|^(tests/(.*))$|"../\1/\2.csproj"|' | paste -sd, | sed 's|/|\\\\|g')
  printf '{"solution":{"path":"%s","projects":[%s]}}' "$solution" "$list" > "$filter"
  if output=$(dotnet build "$filter" -p:ci=true 2>&1); then
    echo "Built after ${SECONDS}s."
  else
    touch "$work/not-built"
    echo 'The build failed:'
    { grep -E ': error |error MSB' <<< "$output" || tail -5 <<< "$output"; } | sed 's/ \[.*//' | sort -u | head -20
  fi
}

run() {
  local title project filter output summary code
  IFS=$'\t' read -r title project filter <<< "$1"
  output=$(dotnet test "$project" --no-build ${filter:+--filter "$filter"} 2>&1)
  code=$?
  summary=$(grep -oE '(Passed|Failed)! .*Duration: [^-]*' <<< "$output" | tr -s ' ')
  # Without a summary, no test ran at all. dotnet doesn't call that a failure.
  echo "$title: ${summary:-NOTHING RAN: $(tail -3 <<< "$output" | tr '\n' ' ')}"
  echo "$summary" >> "$work/summaries"
  if [ $code -ne 0 ] || [[ $summary != Passed!* ]]; then
    touch "$work/failed"
    grep -A 12 -E '^  Failed ' <<< "$output" | cut -c 1-300 | head -60
  fi
}
run_all() {
  local part
  for part in "$@"; do
    while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-6}" ]; do wait -n; done
    run "$part" &
  done
}

[ ${#early_projects[@]} -gt 0 ] && build early "${early_projects[@]}"
if [ ! -e "$work/not-built" ]; then
  # No test needs the program itself, but it has to be compiled as well.
  build late "${projects[@]}" '"Startup/MUnique.OpenMU.Startup.csproj"' &
  building=$!
  run_all "${early_parts[@]}"
  wait $building
fi
[ -e "$work/not-built" ] || run_all "${parts[@]}"
wait
if [ -e "$work/not-built" ]; then echo 'NOT OK'; exit 1; fi
count() { grep -oE "$1: +[0-9]+" "$work/summaries" | awk '{ sum += $2 } END { print sum + 0 }'; }
echo "$(count Passed) passed, $(count Failed) failed, $(count Skipped) skipped, after ${SECONDS}s."
if [ -e "$work/failed" ]; then echo 'NOT OK'; exit 1; fi
echo 'OK'
