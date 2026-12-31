-- Adds 11 new ancient sets for the best armor, which the original game left without any. Our own design, see docs/新套装方案.md.
-- 1. Four small sets, which all classes share, for the last armor below level 380. Three parts have all bonuses:
--    two sets for attack (helm, armor, pants) and two for defense (gloves, boots, a ring and two pendants). They don't
--    need the same places, so one of each kind can be worn together. The Magic Gladiator has no helm, so his gloves
--    count for the attack; the Rage Fighter has no gloves.
-- 2. Seven big sets of the whole armor for level 380, one for each class. The jewelry stays free for half of a small set.
-- The items only become parts of a set with the Jewel of Ancients. An item which belongs to two sets changes to the other
-- one with the next jewel. The sets have no bonus option for single items (+5 vitality of the original ones), and by that
-- the server knows that they don't drop (DropRules.IsDroppableAncientSet).
-- The merchant "Ancient sets" doesn't have them. He would get them if 2026-12-28-unknown-set-items.sql ran again.
-- The client has them with the numbers 50 to 60: run tools/shops/client-items.pl after this file.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The number in the client, the place of the set on its items (1 or 2 in ItemSetType.bmd), and the names.
create temp table new_set on commit drop as
select s.*, ('00000092-' || lpad(to_hex(s.number + 50), 4, '0') || '-0001-0000-000000000000')::uuid as set_id,
  ('00000083-0029-' || lpad(to_hex(s.number), 4, '0') || '-0100-000000000000')::uuid as options_id
from (values
  (50, 'Assault',   '强攻套装'),
  (51, 'Precision', '会心套装'),
  (52, 'Bulwark',   '铁壁套装'),
  (53, 'Vigor',     '生机套装'),
  (54, 'Ares',      '汉斯的暗黑斗神套装'),
  (55, 'Hecate',    '帕希的法魂玄灵套装'),
  (56, 'Artemis',   '安吉拉的紫灵套装'),
  (57, 'Janus',     '凯文的天魔斗神套装'),
  (58, 'Helios',    '阿莱斯的宙斯套装'),
  (59, 'Eos',       '露茜的风影套装'),
  (60, 'Talos',     '贝加的凤魂套装')
) s(number, en, zh);

create temp table new_part on commit drop as
with armor(number, attack, defense) as (values
  -- Which parts of the armor belong to the small sets.
  (17, array[7, 8, 9], array[10, 11]),   -- Dark Knight
  (18, array[7, 8, 9], array[10, 11]),   -- Dark Wizard
  (19, array[7, 8, 9], array[10, 11]),   -- Elf
  (42, array[7, 8, 9], array[10, 11]),   -- Summoner
  (27, array[7, 8, 9], array[10, 11]),   -- Dark Lord
  (20, array[8, 9, 10], array[11]),      -- Magic Gladiator
  (61, array[7, 8, 9], array[11])        -- Rage Fighter
), part(client_set, item_group, number, discriminator) as (
  select 50, unnest(attack), number, 1 from armor
  union all select 51, unnest(attack), number, 2 from armor
  union all select 52, unnest(defense), number, 1 from armor
  union all select 53, unnest(defense), number, 2 from armor
  -- The rings of Ice and Wind, and one pendant for wizardry and one for physical damage. All have an original set in the first place.
  union all values (52, 13, 8, 2), (52, 13, 12, 2), (52, 13, 13, 2), (53, 13, 23, 2), (53, 13, 26, 2), (53, 13, 27, 2)
  union all
  select b.client_set, i."Group", b.number, 1
  from (values (54, 29), (55, 30), (56, 31), (57, 32), (58, 33), (59, 43), (60, 73)) b(client_set, number)
  join config."ItemDefinition" i on i."Number"=b.number and i."Group" between 7 and 11
)
select p.*, s.set_id, i."Id" as item_id
from part p
join new_set s on s.number=p.client_set
left join config."ItemDefinition" i on i."Group"=p.item_group and i."Number"=p.number;
do $$ begin
  if exists (select from new_part where item_id is null) then raise exception 'There is a part which the game does not have.'; end if;
  if (select array_agg(n order by client_set) from (select client_set, count(*)::int n from new_part group by 1) c) <> array[21, 21, 15, 15, 5, 5, 5, 4, 5, 5, 4]
    then raise exception 'A set has another number of parts than planned.'; end if;
  if exists (select from new_part p join config."ItemOfItemSet" o on o."ItemDefinitionId"=p.item_id and o."AncientSetDiscriminator"=p.discriminator and o."ItemSetGroupId"<>p.set_id)
    then raise exception 'The place of a part is taken by another set.'; end if;
end $$;

-- The bonuses. An option needs one part more than its number says, those of the same number come together, and what is
-- after the last part needs the complete set.
create temp table attribute on commit drop as
select * from (values
  ('strength',    'f59709a3-44b0-4147-aaeb-e90cec251641'::uuid, 0),
  ('agility',     '364f1207-00f8-485b-9f2c-74e04cb78c73', 0),
  ('vitality',    '6a0076e4-69dc-42e7-a92b-c8711392ef82', 0),
  ('energy',      '12956b45-007c-453a-ae1f-36475b8cebbf', 0),
  ('leadership',  '35e04272-63f3-4ebb-8fb5-ef2128ddb9f6', 0),
  ('health',      'a6c39a5c-295f-415e-a314-5e9f9a748d27', 0),
  ('defense',     'eb098c46-60d4-4ca6-bbd4-5b6270a1407b', 2),
  ('skill',       'b8b214b1-396b-4ca8-9a77-240aa70a989b', 0),
  ('wizardry',    'd9dbaa2c-ba56-4f7f-a516-8de6354406fe', 1),   -- a factor
  ('double',      '2b8a03e6-1cc2-48a0-8633-3f36e17050f4', 0),   -- the chances are fractions
  ('critical',    'ade8092e-870f-4968-b707-8bfd6cbf8ffc', 0),
  ('excellent',   '577ae8d4-d9e5-4a1f-9a69-45d1a2519eee', 0),
  ('critical damage',  '33f53519-16f3-44c2-9d36-432c36329c78', 0),
  ('excellent damage', '9cb8705a-398d-4158-bc60-d6adbed36a28', 0),
  ('ignore defense',   '56bdc72e-9d37-4eda-8ac8-9e12473966fc', 0)
) a(name, id, aggregate);
create temp table new_option on commit drop as
select o.*, a.id as attribute_id, a.aggregate, row_number() over (partition by o.client_set order by o.number, o.position) as place
from (
  select * from (values
    (50, 1, 1, 'skill', 30.0),
    (50, 2, 1, 'double', 0.10),
    (51, 1, 1, 'critical', 0.20), (51, 1, 2, 'critical damage', 20),
    (51, 2, 1, 'excellent', 0.20), (51, 2, 2, 'excellent damage', 30),
    (52, 1, 1, 'defense', 100),
    (52, 2, 1, 'defense', 150),
    (53, 1, 1, 'health', 250),
    (53, 2, 1, 'vitality', 100), (53, 2, 2, 'ignore defense', 0.05),
    (54, 1, 1, 'health', 150),    (54, 2, 1, 'skill', 30),        (54, 3, 1, 'defense', 50),
    (55, 1, 1, 'energy', 40),     (55, 2, 1, 'wizardry', 1.10),   (55, 3, 1, 'defense', 50),
    (56, 1, 1, 'agility', 40),    (56, 2, 1, 'skill', 30),        (56, 3, 1, 'defense', 50),
    (57, 1, 1, 'strength', 30),   (57, 1, 2, 'energy', 30),       (57, 2, 1, 'defense', 50),   (57, 3, 1, 'skill', 30),
    (58, 1, 1, 'strength', 30),   (58, 1, 2, 'leadership', 30),   (58, 2, 1, 'skill', 30),     (58, 3, 1, 'defense', 60),
    (59, 1, 1, 'energy', 40),     (59, 2, 1, 'wizardry', 1.10),   (59, 3, 1, 'defense', 60),
    (60, 1, 1, 'vitality', 50),   (60, 2, 1, 'defense', 50),      (60, 3, 1, 'skill', 30)
  ) o(client_set, number, position, attribute, value)
  -- What every complete armor gives.
  union all
  select s.number, c.number, 1, c.attribute, c.value
  from new_set s
  cross join (values (4, 'double', 0.10), (5, 'critical', 0.15), (6, 'excellent', 0.15), (7, 'ignore defense', 0.05)) c(number, attribute, value)
  where s.number >= 54
) o
join attribute a on a.name=o.attribute;

insert into config."ItemOptionDefinition" ("Id", "GameConfigurationId", "Name", "AddsRandomly", "AddChance", "MaximumOptionsPerItem")
select s.options_id, g."Id", s.en || ' (Ancient Set)||de=' || s.en || ' (Ancient-Set)||zh-CN=' || s.zh || '属性', false, 0, 0
from new_set s, config."GameConfiguration" g
on conflict ("Id") do update set "Name"=excluded."Name";
insert into config."PowerUpDefinitionValue" ("Id", "Value", "AggregateType")
select md5('new set value ' || o.client_set || ' ' || o.place)::uuid, o.value, o.aggregate from new_option o
on conflict ("Id") do update set "Value"=excluded."Value", "AggregateType"=excluded."AggregateType";
insert into config."PowerUpDefinition" ("Id", "TargetAttributeId", "BoostId")
select md5('new set boost ' || o.client_set || ' ' || o.place)::uuid, o.attribute_id, md5('new set value ' || o.client_set || ' ' || o.place)::uuid from new_option o
on conflict ("Id") do update set "TargetAttributeId"=excluded."TargetAttributeId";
insert into config."IncreasableItemOption"
select (jsonb_populate_record(t, jsonb_build_object('Id', '00000088-0029-' || lpad(to_hex(o.client_set), 4, '0') || '-' || lpad(to_hex(o.place), 2, '0') || '00-000000000000',
  'ItemOptionDefinitionId', s.options_id, 'PowerUpDefinitionId', md5('new set boost ' || o.client_set || ' ' || o.place)::uuid, 'Number', o.number))).*
from new_option o
join new_set s on s.number=o.client_set
join config."IncreasableItemOption" t on t."Id"='00000088-0029-000c-0100-000000000000'   -- an option of the set Vicious as the template
on conflict ("Id") do update set "Number"=excluded."Number";
insert into config."ItemSetGroup" ("Id", "GameConfigurationId", "Name", "AlwaysApplies", "CountDistinct", "MinimumItemCount", "SetLevel", "OptionsId")
select s.set_id, g."Id", s.en || '||zh-CN=' || s.zh, false, true, 2, 0, s.options_id
from new_set s, config."GameConfiguration" g
on conflict ("Id") do update set "Name"=excluded."Name";
insert into config."ItemOfItemSet" ("Id", "ItemSetGroupId", "ItemDefinitionId", "BonusOptionId", "AncientSetDiscriminator")
select md5('new set part ' || p.set_id || p.item_id)::uuid, p.set_id, p.item_id, null, p.discriminator from new_part p
on conflict ("Id") do nothing;
insert into config."ItemDefinitionItemSetGroup" ("ItemDefinitionId", "ItemSetGroupId")
select p.item_id, p.set_id from new_part p
on conflict do nothing;

select s.number as "set", s.en, s.zh, (select count(*) from config."ItemOfItemSet" o where o."ItemSetGroupId"=s.set_id) as parts,
  (select string_agg(o."Number" + 1 || ': ' || split_part(a."Designation", '||', 1) || ' ' || v."Value"::numeric(6, 2), ', ' order by o."Number", o."Id")
   from config."IncreasableItemOption" o join config."PowerUpDefinition" p on p."Id"=o."PowerUpDefinitionId" join config."PowerUpDefinitionValue" v on v."Id"=p."BoostId"
   join config."AttributeDefinition" a on a."Id"=p."TargetAttributeId" where o."ItemOptionDefinitionId"=s.options_id) as bonuses
from new_set s order by 1;
commit;
