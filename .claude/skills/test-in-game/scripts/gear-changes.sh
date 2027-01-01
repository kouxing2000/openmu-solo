#!/usr/bin/env bash
# Shows what characters did with the gear they wear since a backup: levels, additional options and money.
# To see whether teammates upgrade their gear as they should, e.g. after team-test.js with TOWN=20.
#   bash .claude/skills/test-in-game/scripts/gear-changes.sh server/backups/<file>.dump <character> [character ...]
# It only reads. The server saves the characters now and then, and when they leave: wait a minute or stop it before.
cd "$(dirname "$0")/../../../.." || exit 1
[ $# -ge 2 ] && [ -f "$1" ] && [ -f server/db.env ] || { echo 'usage: gear-changes.sh <backup> <character> [character ...]'; exit 2; }
backup=$1; shift
. .claude/skills/test-in-game/scripts/db-env.sh
export PGPASSWORD=$DB_ADMIN_PW PGCLIENTENCODING=UTF8 PGOPTIONS='-c default_transaction_read_only=on'
command -v psql > /dev/null || PATH="$(ls -d '/c/Program Files/PostgreSQL/'*/bin | sort -V | tail -1):$PATH"
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
pg_restore -a -n data -t Item -t ItemStorage -t ItemOptionLink -f "$work/before.sql" "$backup" || exit 1
names=
for name in "$@"; do names+="'${name//\'/\'\'}',"; done
psql -h localhost -U "$DB_ADMIN_USER" -w -d openmu -v ON_ERROR_STOP=1 -At -F'|' > "$work/now.txt" <<SQL || exit 1
select c."Name",
  (select v."Value" from data."StatAttribute" v join config."AttributeDefinition" a on a."Id"=v."DefinitionId" where v."CharacterId"=c."Id" and a."Designation" like 'Level%' limit 1),
  s."Money", s."Id", i."Id", split_part(d."Name", '||', 1), i."Level", o."Id", o."Level", i."ItemSlot"
from data."Character" c
join data."ItemStorage" s on s."Id"=c."InventoryId"
join data."Item" i on i."ItemStorageId"=s."Id" and i."ItemSlot" < 12
join config."ItemDefinition" d on d."Id"=i."DefinitionId"
left join lateral (
  select l."ItemOptionId" as "Id", l."Level"
  from data."ItemOptionLink" l
  join config."IncreasableItemOption" x on x."Id"=l."ItemOptionId"
  join config."ItemOptionType" t on t."Id"=x."OptionTypeId"
  where l."ItemId"=i."Id" and t."Name" like 'Option%' limit 1) o on true
where c."Name" in (${names%,})
order by 1, i."ItemSlot"
SQL
psql -h localhost -U "$DB_ADMIN_USER" -w -d openmu -v ON_ERROR_STOP=1 -At -F'|' > "$work/names.txt" <<< 'select "Id", split_part("Name", '"'||'"', 1) from config."ItemDefinition"' || exit 1
node - "$(cygpath -m "$work")" <<'JS'
const fs = require('fs'), work = process.argv[2];
// The tables of the backup, each as a list of objects.
const tables = {};
let table, columns;
for (const line of fs.readFileSync(work + '/before.sql', 'utf8').split(/\r?\n/)) {
  const head = /^COPY data\."(\w+)" \((.*)\) FROM stdin;$/.exec(line);
  if (head) { table = tables[head[1]] = []; columns = head[2].split(', ').map(c => c.replace(/"/g, '')); }
  else if (line === '\\.') table = undefined;
  else if (table) { const values = line.split('\t'); table.push(Object.fromEntries(columns.map((c, i) => [c, values[i]]))); }
}
const items = new Map(tables.Item.map(i => [i.Id, i])), money = new Map(tables.ItemStorage.map(s => [s.Id, +s.Money]));
const options = new Map(tables.ItemOptionLink.map(l => [l.ItemId + l.ItemOptionId, +l.Level]));
const names = new Map(fs.readFileSync(work + '/names.txt', 'utf8').trim().split(/\r?\n/).map(line => line.split('|')));
const worn = new Map(tables.Item.filter(i => +i.ItemSlot < 12).map(i => [i.ItemStorageId + i.ItemSlot, i]));
const owners = {}, million = value => (value / 1e6).toFixed(1);
for (const line of fs.readFileSync(work + '/now.txt', 'utf8').trim().split(/\r?\n/).filter(Boolean)) {
  const [name, level, cash, storage, id, item, itemLevel, option, optionLevel, slot] = line.split('|');
  const owner = owners[name] ??= { level, cash: +cash, before: money.get(storage), changes: [] };
  const old = items.get(id), oldOption = option ? options.get(id + option) ?? 0 : 0;
  const replaced = worn.get(storage + slot);
  if (!old || +old.ItemSlot >= 12) owner.changes.push(`new: ${item} +${itemLevel}/${optionLevel * 4}${replaced ? ` instead of ${names.get(replaced.DefinitionId)} +${replaced.Level}` : ''}`);
  else if (+itemLevel !== +old.Level || option && +optionLevel !== oldOption) owner.changes.push(`${item} +${old.Level}/${oldOption * 4} -> +${itemLevel}/${optionLevel * 4}`);
}
if (!Object.keys(owners).length) console.log('None of these characters was found.');
for (const [name, o] of Object.entries(owners))
  console.log(`${name}, level ${o.level}, money ${o.before === undefined ? '?' : million(o.before)} -> ${million(o.cash)} M: ${o.changes.join('; ') || 'nothing changed'}`);
JS
