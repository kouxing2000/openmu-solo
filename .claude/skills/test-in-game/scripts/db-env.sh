# Reads how to reach the database from server/db.env, in the root of the repository: . .claude/skills/test-in-game/scripts/db-env.sh
# Somebody may have written the password by hand, so it's taken as it stands there and never run as a command.
while read -r line; do
  case $line in DB_ADMIN_USER=*|DB_ADMIN_PW=*|DB_HOST=*) export "${line%%=*}=${line#*=}" ;; esac
done < <(sed 's/^\xef\xbb\xbf//; s/[[:space:]]*$//' server/db.env; echo)
unset line
