-- Adds the armor between the small sets of 2026-12-30-new-sets.sql and level 380 to these sets: Great Dragon, Dark Soul,
-- Red Spirit, Hurricane and Dark Master. They need no level 380 either and have more defense. The parts of both kinds count
-- together, so the armor can be replaced piece by piece without losing the bonuses, which stay as they are.
-- The Rage Fighter has no armor like this. That of the Summoner (Lilium) needs level 380 in the client.
-- See docs/新套装方案.md. The client needs the same: run tools/shops/client-items.pl after this file.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temp table armor_part on commit drop as
with armor(number, attack, defense) as (values
  (21, array[7, 8, 9], array[10, 11]),   -- Great Dragon, Dark Knight
  (22, array[7, 8, 9], array[10, 11]),   -- Dark Soul, Dark Wizard
  (24, array[7, 8, 9], array[10, 11]),   -- Red Spirit, Elf
  (28, array[7, 8, 9], array[10, 11]),   -- Dark Master, Dark Lord
  (23, array[8, 9, 10], array[11])       -- Hurricane, Magic Gladiator: he has no helm, so the gloves count for the attack
), part(client_set, item_group, number, discriminator) as (
  select 50, unnest(attack), number, 1 from armor
  union all select 51, unnest(attack), number, 2 from armor
  union all select 52, unnest(defense), number, 1 from armor
  union all select 53, unnest(defense), number, 2 from armor
)
select p.*, ('00000092-' || lpad(to_hex(p.client_set + 50), 4, '0') || '-0001-0000-000000000000')::uuid as set_id, i."Id" as item_id
from part p left join config."ItemDefinition" i on i."Group"=p.item_group and i."Number"=p.number;
do $$ begin
  if (select count(distinct g."Id") from config."ItemSetGroup" g join armor_part p on p.set_id=g."Id") <> 4 then raise exception 'Run 2026-12-30-new-sets.sql first.'; end if;
  if exists (select from armor_part where item_id is null) then raise exception 'There is a part which the game does not have.'; end if;
  if exists (select from armor_part p join config."ItemOfItemSet" o on o."ItemDefinitionId"=p.item_id and o."AncientSetDiscriminator"=p.discriminator and o."ItemSetGroupId"<>p.set_id)
    then raise exception 'The place of a part is taken by another set.'; end if;
end $$;

insert into config."ItemOfItemSet" ("Id", "ItemSetGroupId", "ItemDefinitionId", "BonusOptionId", "AncientSetDiscriminator")
select md5('new set part ' || p.set_id || p.item_id)::uuid, p.set_id, p.item_id, null, p.discriminator from armor_part p
on conflict ("Id") do nothing;
insert into config."ItemDefinitionItemSetGroup" ("ItemDefinitionId", "ItemSetGroupId")
select p.item_id, p.set_id from armor_part p
on conflict do nothing;

select p.client_set as "set", split_part(g."Name", '||', 1) as name, count(*) as added,
  (select count(*) from config."ItemOfItemSet" o where o."ItemSetGroupId"=p.set_id) as parts
from armor_part p join config."ItemSetGroup" g on g."Id"=p.set_id group by 1, 2, p.set_id order by 1;
commit;
