-- The merchant of the ancient sets (number 799) also sells unknown rings and pendants: one ring and one pendant for each
-- class, right of its armor. What the player gets always belongs to an ancient set whose armor this class can wear, and
-- each of these sets is equally probable. No set of the summoner has a pendant.
-- They are the 13 new items 13:270 to 13:283, number 270 + 2 * class + part (0 = ring, 1 = pendant).
-- Some rings and pendants belong to two sets. The class of the unknown item tells the server which of them it has to be.
-- The prices have to be the same in tools/shops/client-items.pl.
-- After 2026-12-28-unknown-set-items.sql. After 2026-12-28-unknown-excellent-items.sql, which writes the whole
-- configuration of Moss, run both again. Can be repeated.
-- Made on 2026-12-29, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temp table set_jewelry on commit drop as
select 270 + 2 * c.i + p.i as number, c.i as class_group, c.class, 16 * c.i + 5 + p.i as slot, p.slot as item_slot,
  'Ancient ' || c.en || ' ' || p.en || '||de=Antike' || p.de || ' (' || c.de || ')||zh-CN=' || c.zh || '套装' || p.zh as name
from (values
  (0,  3, 'Wizard', 'Zauberer', '法师'),
  (1,  7, 'Knight', 'Ritter', '战士'),
  (2, 11, 'Elf', 'Elfen', '弓箭手'),
  (3, 13, 'Gladiator', 'Gladiatoren', '魔剑士'),
  (4, 17, 'Lord', 'Fürsten', '圣导师'),
  (5, 23, 'Summoner', 'Beschwörer', '召唤术士'),
  (6, 25, 'Fighter', 'Kämpfer', '格斗家')
) c(i, class, en, de, zh)
cross join (values
  (0, 10, 'Ring', 'r Ring', '戒指'),
  (1,  9, 'Pendant', 'r Anhänger', '项链')
) p(i, slot, en, de, zh)
where (c.i, p.i) <> (5, 1);

insert into config."ItemDefinition"
select (jsonb_populate_record(i, jsonb_build_object('Id', '00000080-000d-' || lpad(to_hex(u.number), 4, '0') || '-0000-000000000000', 'Number', u.number, 'Name', u.name, 'Width', 1, 'Height', 1))).*
from config."ItemDefinition" i, set_jewelry u
where i."Group"=13 and i."Number"=71
on conflict ("Id") do nothing;

insert into config."ItemDefinitionCharacterClass" ("ItemDefinitionId", "CharacterClassId")
select i."Id", c."Id"
from set_jewelry u
join config."ItemDefinition" i on i."Group"=13 and i."Number"=u.number
join config."CharacterClass" c on c."Number" / 4 = u.class_group
on conflict do nothing;

insert into data."Item" ("Id", "ItemStorageId", "DefinitionId", "ItemSlot", "Durability", "Level", "HasSkill", "SocketCount", "PetExperience")
select ('00001100-031f-' || lpad(to_hex(u.slot), 4, '0') || '-0000-000000000000')::uuid, '00001000-031f-0000-0000-000000000000', i."Id", u.slot, 1, 0, false, 0, 0
from set_jewelry u
join config."ItemDefinition" i on i."Group"=13 and i."Number"=u.number
on conflict ("Id") do nothing;

-- The set of a ring or a pendant is the one of which the class can wear the most parts, like in RandomAncientSet.cs.
-- It's only sold, if the class can wear the whole armor. There are no helms for magic gladiators, and no gloves for fighters.
create temp table jewelry_rewards on commit drop as
with parts as (
  select u.number as good, i."Number" as item_number, x."ItemSetGroupId" as set_id,
    part."Group" as part_group, u.class,
    exists (select from config."ItemDefinitionCharacterClass" q join config."CharacterClass" c on c."Id"=q."CharacterClassId"
      where q."ItemDefinitionId"=part."Id" and c."Number"=u.class) as wearable
  from set_jewelry u
  join config."ItemSlotType" t on t."ItemSlots"::text ~ ('\m' || u.item_slot || '\M')
  join config."ItemDefinition" i on i."Group"=13 and i."ItemSlotId"=t."Id" and i."IsActive"
  join config."ItemOfItemSet" x on x."ItemDefinitionId"=i."Id" and x."AncientSetDiscriminator">0
  join config."ItemOfItemSet" y on y."ItemSetGroupId"=x."ItemSetGroupId"
  join config."ItemDefinition" part on part."Id"=y."ItemDefinitionId"
), sets as (
  select good, item_number, set_id, count(*) filter (where not wearable) as missing,
    count(*) filter (where not wearable and part_group between 7 and 11 and (class, part_group) not in ((13, 7), (25, 10))) as missing_armor
  from parts group by good, item_number, set_id
), best as (
  select distinct on (good, item_number) * from sets order by good, item_number, missing
)
select good, item_number, 600 / count(*) over (partition by good, set_id) as weight, set_id
from best where missing_armor=0;

do $$ begin
  if exists (select from set_jewelry u where not exists (select from jewelry_rewards r where r.good=u.number)) then
    raise exception 'There is an unknown ring or pendant without a possible reward.';
  end if;
  if not exists (select from config."PlugInConfiguration" where "TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb' and "CustomConfiguration" like '%"RewardGroups"%') then
    raise exception 'The configuration of Moss was not found.';
  end if;
end $$;

-- The other values stay in their order: "$id" has to be the first property of each object, so this is json and not jsonb.
update config."PlugInConfiguration" p
set "CustomConfiguration"=(
  select json_object_agg(e.key, case when e.key='RewardGroups' then json_build_object('$id', '', '$values', (
      select json_agg(g.reward_group order by g.place, g.good) from (
        select 0 as place, (o.reward_group->>'MossItemNumber')::int as good, o.reward_group
        from json_array_elements(e.value->'$values') o(reward_group)
        where (o.reward_group->>'MossItemNumber')::int not in (select number from set_jewelry)
        union all
        select 1, r.good, json_build_object('$id', '', 'MossItemGroup', 13, 'MossItemNumber', r.good, 'Price', 2000000,
          'Rewards', json_build_object('$id', '', '$values', json_agg(
            json_build_object('$id', '', 'ItemGroup', 13, 'ItemNumber', r.item_number, 'Announce', false, 'Weight', r.weight, 'AncientChancePercentage', 100)
            order by r.item_number)))
        from jewelry_rewards r group by r.good
      ) g))
    else e.value end order by e.place)
  from json_each(p."CustomConfiguration"::json) with ordinality e(key, value, place))::text
where p."TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb';

select r.good, split_part(u.name, 'zh-CN=', 2) as name, string_agg(r.item_number || ' ' || split_part(s."Name", '||', 1) || ' (' || r.weight || ')', ', ' order by r.item_number) as possible_items
from jewelry_rewards r join set_jewelry u on u.number=r.good join config."ItemSetGroup" s on s."Id"=r.set_id
group by r.good, u.name order by r.good;
commit;
