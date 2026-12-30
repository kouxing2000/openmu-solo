-- Brings the 11 inherited sets into the game: the armor with the numbers 62 to 72 in the groups 7 to 11.
-- In the original game they came from tickets of the cash shop, wore out for good and couldn't be upgraded. This server
-- had the items, but no way to get them and none of the bonuses which the client describes. Now they are like other armor:
-- they can be upgraded, repaired, stored and sold. They keep what is special: they need a level (1 or 150), and neither
-- strength nor agility.
-- 1. What they lack is copied from the armor which looks the same: durability, luck, the additional option, the defense
--    of each level, the speed of gloves and boots, and the bonuses for five parts, also those from +10 on.
-- 2. The bonuses of the 11 sets are the ones which the client writes, with the numbers 39 to 49 in its ItemSetOption files.
--    The client only shows a set for ancient items, so they are ancient sets, in the first place of its ItemSetType file.
-- 3. They have fixed prices: 1 million for a part of level 1, and 3 millions for one of level 150, like the Jewel of Ancients.
-- They don't drop, so bots neither get nor buy them: DropsFromMonsters stays off, and bots plan with nothing else.
-- tools/shops/make-shops.pl has the merchants, and tools/shops/client-items.pl changes the client: run both after this file.
-- The merchant "Ancient sets" doesn't have these sets. He would get them if 2026-12-28-unknown-set-items.sql ran again.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The number of the armor, the one of the armor which looks the same, the number of the set in the client, and the names.
create temp table inherited on commit drop as
select s.*, case when s.number <= 65 then 1 else 150 end as level
from (values
  (62,  6, 39, 'Moros',   '翡翠',       'Scale'),
  (63, 11, 40, 'Dione',   '天蚕',       'Silk'),
  (64,  7, 41, 'Hades',   '魔王',       'Sphinx'),
  (65, 39, 42, 'Ophion',  '飓风',       'Mistery'),
  (66, 26, 43, 'Meter',   '圣魂',       'Adamantine'),
  (67,  1, 44, 'Hegaton', '龙王',       'Dragon'),
  (68, 14, 45, 'Castol',  '女神',       'Guardian'),
  (69,  3, 46, 'Taros',   '传说',       'Legendary'),
  (70, 40, 47, 'Nemesis', '红翼',       'Red Wing'),
  (71, 15, 48, 'Amis',    '亚特兰蒂斯', 'Storm Crow'),
  (72, 60, 49, 'Trite',   '暴风毁灭',   'Storm Jahad')
) s(number, model, client_set, en, zh, armor);
create temp table inherited_item on commit drop as
select s.*, i."Id" as id, i."Group" as item_group, m."Id" as model_id, m."Durability" as durability, m."Name" as model_name
from inherited s
join config."ItemDefinition" i on i."Number"=s.number and i."Group" between 7 and 11
join config."ItemDefinition" m on m."Number"=s.model and m."Group"=i."Group";
do $$ begin
  if (select count(*) from inherited_item) <> 53 then raise exception 'There should be 53 parts, each with an armor which looks the same.'; end if;
end $$;

insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select md5('inherited price ' || p.level)::uuid, g."Id", p.name, p.price, 0, 0, 0
from config."GameConfiguration" g
cross join (values
  (1, 'Inherited armor of level 1||zh-CN=传承装备（1 级）', '1000000'),
  (150, 'Inherited armor of level 150||zh-CN=传承装备（150 级）', '3000000')
) p(level, name, price)
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula";

update config."ItemDefinition" i
set "MaximumItemLevel"=15, "Durability"=x.durability, "PriceDefinitionId"=md5('inherited price ' || x.level)::uuid,
  "IsStorable"=true, "IsTradable"=true, "IsDroppable"=true, "IsRepairable"=true, "IsPersonalStoreSellable"=true, "IsSellableToNpc"=true, "DropsFromMonsters"=false
from inherited_item x where i."Id"=x.id;

-- The defense, and what gloves and boots have in addition.
update config."ItemBasePowerUpDefinition" b set "BonusPerLevelTableId"=m."BonusPerLevelTableId"
from inherited_item x
join config."ItemBasePowerUpDefinition" m on m."ItemDefinitionId"=x.model_id
where b."ItemDefinitionId"=x.id and b."TargetAttributeId"=m."TargetAttributeId" and b."AggregateType"=m."AggregateType";
insert into config."ItemBasePowerUpDefinition"
select (jsonb_populate_record(m, jsonb_build_object('Id', md5('inherited power-up ' || x.id || m."Id")::uuid, 'ItemDefinitionId', x.id))).*
from inherited_item x
join config."ItemBasePowerUpDefinition" m on m."ItemDefinitionId"=x.model_id
where not exists (select from config."ItemBasePowerUpDefinition" b where b."ItemDefinitionId"=x.id and b."TargetAttributeId"=m."TargetAttributeId" and b."AggregateType"=m."AggregateType");

-- Luck and the additional option. Excellent items can't be parts of a set, so that option isn't needed.
insert into config."ItemDefinitionItemOptionDefinition" ("ItemDefinitionId", "ItemOptionDefinitionId")
select distinct x.id, l."ItemOptionDefinitionId"
from inherited_item x
join config."ItemDefinitionItemOptionDefinition" l on l."ItemDefinitionId"=x.model_id
join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=l."ItemOptionDefinitionId"
where o."OptionTypeId" in ('3e3e9be8-4e16-4f27-a7cf-986d48454d76', 'f193f91e-86d7-4456-add8-a3667e731303')
on conflict do nothing;

-- The bonuses for wearing all parts of the same armor: the defense rate, and the defense from +10 on.
create temp table armor_bonus on commit drop as
select x.number, x.zh, x.armor, g."Id" as model_group, md5('inherited bonus ' || x.number || g."Id")::uuid as id
from inherited x
join config."ItemSetGroup" g on g."AlwaysApplies" and exists (
  select from config."ItemOfItemSet" o join config."ItemDefinition" d on d."Id"=o."ItemDefinitionId"
  where o."ItemSetGroupId"=g."Id" and d."Number"=x.model and d."Group"=8);
insert into config."ItemSetGroup"
select (jsonb_populate_record(g, jsonb_build_object('Id', b.id, 'Name', case when g."SetLevel"=0
  then 'Inherited ' || b.armor || ' Defense Rate Bonus||zh-CN=传承的' || b.zh || '套装防御成功率加成'
  else 'Inherited ' || b.armor || ' Defense Bonus (Level ' || g."SetLevel" || ')||zh-CN=传承的' || b.zh || '套装防御力加成（+' || g."SetLevel" || '）' end))).*
from armor_bonus b join config."ItemSetGroup" g on g."Id"=b.model_group
on conflict ("Id") do nothing;

-- The sets. Each option has the number of parts which it needs, less one. Those after the last part need the complete set.
create temp table inherited_option on commit drop as
select x.number, x.client_set, o.number as option_number, o.attribute::uuid as attribute, o.value, case when o.attribute='eb098c46-60d4-4ca6-bbd4-5b6270a1407b' then 2 else 0 end as aggregate
from inherited x
join (values
  -- Maximum health, skill damage, defense, double damage; critical and excellent chance and damage.
  (62, 65, 1, 'a6c39a5c-295f-415e-a314-5e9f9a748d27', 30),
  (62, 65, 2, 'b8b214b1-396b-4ca8-9a77-240aa70a989b', 25),
  (62, 65, 3, 'eb098c46-60d4-4ca6-bbd4-5b6270a1407b', 20),
  (62, 65, 4, '2b8a03e6-1cc2-48a0-8633-3f36e17050f4', 0.1),
  (62, 65, 5, 'ade8092e-870f-4968-b707-8bfd6cbf8ffc', 0.1),
  (62, 65, 6, '577ae8d4-d9e5-4a1f-9a69-45d1a2519eee', 0.1),
  (62, 65, 7, '33f53519-16f3-44c2-9d36-432c36329c78', 10),
  (62, 65, 8, '9cb8705a-398d-4158-bc60-d6adbed36a28', 10),
  -- Maximum health, defense, double damage; critical and excellent chance and damage. The chance to ignore the defense follows.
  (66, 72, 1, 'a6c39a5c-295f-415e-a314-5e9f9a748d27', 50),
  (66, 72, 2, 'eb098c46-60d4-4ca6-bbd4-5b6270a1407b', 40),
  (66, 72, 3, '2b8a03e6-1cc2-48a0-8633-3f36e17050f4', 0.15),
  (66, 72, 4, 'ade8092e-870f-4968-b707-8bfd6cbf8ffc', 0.15),
  (66, 72, 5, '577ae8d4-d9e5-4a1f-9a69-45d1a2519eee', 0.15),
  (66, 72, 6, '33f53519-16f3-44c2-9d36-432c36329c78', 20),
  (66, 72, 7, '9cb8705a-398d-4158-bc60-d6adbed36a28', 20)
) o(first, last, number, attribute, value) on x.number between o.first and o.last
union all
select x.number, x.client_set, 8, p."TargetAttributeId", 0.05, 0
from inherited x
join config."IncreasableItemOption" o on o."Id"='00000088-0029-000c-0600-000000000000'   -- the last bonus of the set Vicious
join config."PowerUpDefinition" p on p."Id"=o."PowerUpDefinitionId"
where x.level=150;
create temp table inherited_set on commit drop as
select x.*, ('00000092-' || lpad(to_hex(x.number), 4, '0') || '-0001-0000-000000000000')::uuid as set_id,
  ('00000083-0029-' || lpad(to_hex(x.client_set), 4, '0') || '-0100-000000000000')::uuid as options_id
from inherited x;

insert into config."ItemOptionDefinition" ("Id", "GameConfigurationId", "Name", "AddsRandomly", "AddChance", "MaximumOptionsPerItem")
select s.options_id, g."Id", s.en || ' (Ancient Set)||de=' || s.en || ' (Ancient-Set)||zh-CN=传承的' || s.zh || '套装属性', false, 0, 0
from inherited_set s, config."GameConfiguration" g
on conflict ("Id") do update set "Name"=excluded."Name";
insert into config."PowerUpDefinitionValue" ("Id", "Value", "AggregateType")
select md5('inherited value ' || o.number || ' ' || o.option_number)::uuid, o.value, o.aggregate from inherited_option o
on conflict ("Id") do update set "Value"=excluded."Value", "AggregateType"=excluded."AggregateType";
insert into config."PowerUpDefinition" ("Id", "TargetAttributeId", "BoostId")
select md5('inherited boost ' || o.number || ' ' || o.option_number)::uuid, o.attribute, md5('inherited value ' || o.number || ' ' || o.option_number)::uuid from inherited_option o
on conflict ("Id") do update set "TargetAttributeId"=excluded."TargetAttributeId";
insert into config."IncreasableItemOption"
select (jsonb_populate_record(t, jsonb_build_object('Id', '00000088-0029-' || lpad(to_hex(o.client_set), 4, '0') || '-' || lpad(to_hex(o.option_number), 2, '0') || '00-000000000000',
  'ItemOptionDefinitionId', s.options_id, 'PowerUpDefinitionId', md5('inherited boost ' || o.number || ' ' || o.option_number)::uuid, 'Number', o.option_number))).*
from inherited_option o
join inherited_set s on s.number=o.number
join config."IncreasableItemOption" t on t."Id"='00000088-0029-000c-0100-000000000000'
on conflict ("Id") do nothing;
insert into config."ItemSetGroup" ("Id", "GameConfigurationId", "Name", "AlwaysApplies", "CountDistinct", "MinimumItemCount", "SetLevel", "OptionsId")
select s.set_id, g."Id", s.en || '||zh-CN=传承的' || s.zh || '套装', false, true, 2, 0, s.options_id
from inherited_set s, config."GameConfiguration" g
on conflict ("Id") do update set "Name"=excluded."Name";

-- Which parts belong to them. Ancient sets have the number 1 or 2 on their items, the bonuses for the same armor have 0.
create temp table inherited_part on commit drop as
select x.id as item_id, s.set_id, 1 as discriminator from inherited_item x join inherited_set s on s.number=x.number
union all
select x.id, b.id, 0 from inherited_item x join armor_bonus b on b.number=x.number;
insert into config."ItemOfItemSet" ("Id", "ItemSetGroupId", "ItemDefinitionId", "BonusOptionId", "AncientSetDiscriminator")
select md5('inherited part ' || p.set_id || p.item_id)::uuid, p.set_id, p.item_id, null, p.discriminator from inherited_part p
on conflict ("Id") do nothing;
insert into config."ItemDefinitionItemSetGroup" ("ItemDefinitionId", "ItemSetGroupId")
select p.item_id, p.set_id from inherited_part p
on conflict do nothing;

-- Some parts have another Chinese name in the client, which is what the player sees.
update config."ItemDefinition" i set "Name"=split_part(i."Name", '||zh-CN=', 1) || '||zh-CN=' || n.name
from (values
  (8, 63, '天蚕之铠'), (9, 63, '天蚕之护腿'), (10, 63, '天蚕之护手'),
  (8, 64, '魔王之铠'), (9, 64, '魔王之护腿'), (10, 64, '魔王之护手'), (11, 64, '魔王之靴'),
  (9, 68, '女神之护腿'), (10, 68, '女神之护手'),
  (9, 69, '传说之护腿'), (10, 69, '传说之护手'),
  (7, 72, '暴风毁灭之盔'), (8, 72, '暴风毁灭之铠'), (9, 72, '暴风毁灭护腿'), (11, 72, '暴风毁灭之靴')
) n(item_group, number, name)
where i."Group"=n.item_group and i."Number"=n.number;

select x.client_set as "set", g."Name" as name, (select count(*) from config."ItemOfItemSet" o where o."ItemSetGroupId"=g."Id") as parts,
  (select count(*) from config."IncreasableItemOption" o where o."ItemOptionDefinitionId"=g."OptionsId") as bonuses,
  (select count(*) from armor_bonus b where b.number=x.number) as armor_bonuses
from inherited_set x join config."ItemSetGroup" g on g."Id"=x.set_id order by 1;
commit;
