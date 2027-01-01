#!/usr/bin/env bash
# Checks before a commit or a push whether the patches fit the source code, and that nothing private is in the repository.
# It changes nothing.
#   bash .claude/skills/before-commit/scripts/check-repo.sh
cd "$(dirname "$0")/../../../.." || exit 1
root=$PWD
failed=0
ok() { echo "ok      $1"; }
bad() { echo "NOT OK  $1"; failed=1; }
skipped() { echo "-       $1, not checked"; }

# What is in the patches is compared with the last commit, so nothing may be left over in the folder.
check_source() { # folder, folder of the patches, files which the build changes
  local folder=$1 patches=$root/patches/$2 leftover base index tree
  if [ ! -d "$folder/.git" ]; then
    [ "$folder" = OpenMU ] && bad "$folder isn't here, so its patches can't be checked" || skipped "$folder isn't here"
    return
  fi
  leftover=$(git -C "$folder" status --porcelain | grep -vE "${3:-^$}")
  [ -z "$leftover" ] && ok "$folder: everything is committed" || bad "$folder: not committed yet:"$'\n'"$leftover"
  base=$(tr -d '\r\n' < "$patches/base.txt")
  index=$(mktemp -u)
  tree=$(cd "$folder" && export GIT_INDEX_FILE=$index && git read-tree "$base" && git apply --cached --whitespace=nowarn "$patches"/*.patch && git write-tree)
  rm -f "$index"
  if [ -n "$tree" ] && [ "$tree" = "$(git -C "$folder" rev-parse 'main^{tree}')" ]; then
    ok "$folder: the patches give the same code as main"
  else
    bad "$folder: the patches don't give the code of main. Run tools/make-patches.ps1"
  fi
}
check_source OpenMU openmu 'BasicModelConverter\.Generated\.cs|src/Web/Map/wwwroot/js'
check_source MuMainSrc mumain

files=$(cat patches/openmu/*.patch | grep -ac '^diff --git')
if grep -q "应该是 $files 个文件" AGENTS.md; then ok "AGENTS.md names $files files"; else bad "AGENTS.md should say: 应该是 $files 个文件"; fi

# Private things: the values are only compared, never shown.
hidden=$(git ls-files -ci --exclude-standard)
[ -z "$hidden" ] && ok 'no ignored file is in the repository' || bad "these files should be ignored:"$'\n'"$hidden"
if [ -f server/db.env ]; then
  found=
  while IFS='=' read -r key value; do
    value=${value%$'\r'}
    case $key in *PW*|*PASS*)
      if [ ${#value} -lt 6 ]; then skipped "$key is too short to look for"; continue; fi
      git grep -qIF --untracked -e "$value" && found+=" $key" ;; esac
  done < server/db.env
  [ -z "$found" ] && ok 'no password of the database is in the repository' || bad "in the repository:$found"
fi
keys=$(git grep -lIE --untracked -e '(^|[^A-Za-z0-9])sk-[A-Za-z0-9_-]{20}|gh[pousr]_[A-Za-z0-9]{30}|github_pat_[A-Za-z0-9_]{20}|AIza[A-Za-z0-9_-]{30}')
[ -z "$keys" ] && ok 'nothing looks like a key of OpenAI, Anthropic, Google or GitHub' || bad "a key could be in:"$'\n'"$keys"
for folder in . OpenMU MuMainSrc; do
  [ -d "$folder/.git" ] || continue
  remote=origin; [ $folder = . ] || remote=fork
  # The next commit gets this address, and the ones which aren't pushed yet have theirs already.
  git -C $folder var GIT_AUTHOR_IDENT | grep -q '@users.noreply.github.com>' || bad "$folder: git would write a private address into the next commit"
  git -C $folder rev-parse -q --verify $remote/main > /dev/null || { skipped "$folder has no $remote/main, so its commits"; continue; }
  mails=$(git -C $folder log --format='%ae%n%ce' $remote/main..main | grep -v '@users.noreply.github.com$' | sort -u | wc -l)
  [ "$mails" -eq 0 ] && ok "$folder: the new commits have no private address" || bad "$folder: a new commit has a private address"
done

# Windows PowerShell 5.1 reads Chinese only with a BOM, and cmd needs CRLF.
wrong=
while IFS= read -r file; do
  [ -f "$file" ] || continue
  [ "$(tr -cd '\n' < "$file" | wc -c)" -eq "$(tr -cd '\r' < "$file" | wc -c)" ] || wrong+=$'\n'"$file: needs CRLF"
  case $file in *.ps1)
    if LC_ALL=C grep -q '[^ -~[:space:]]' "$file" && [ "$(head -c 3 "$file" | od -An -tx1 | tr -d ' \n')" != efbbbf ]; then wrong+=$'\n'"$file: needs a BOM"; fi ;;
  esac
done < <(git -c core.quotepath=off ls-files -co --exclude-standard '*.ps1' '*.cmd')
[ -z "$wrong" ] && ok 'line ends and BOM of .ps1 and .cmd' || bad "scripts:$wrong"

if command -v powershell.exe > /dev/null; then
  wrong=$(git -c core.quotepath=off ls-files -co --exclude-standard '*.ps1' | powershell.exe -NoProfile -Command '
    $input | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { $name = $_; $errors = $null
      [void][Management.Automation.Language.Parser]::ParseFile((Convert-Path -LiteralPath $name), [ref]$null, [ref]$errors)
      $errors | ForEach-Object { "${name}:$($_.Extent.StartLineNumber): $($_.Message)" } }')
  [ -z "$wrong" ] && ok 'Windows PowerShell can read every .ps1' || bad "scripts:"$'\n'"$wrong"
else
  skipped 'Windows PowerShell is not here, so whether it can read every .ps1'
fi

exit $failed
