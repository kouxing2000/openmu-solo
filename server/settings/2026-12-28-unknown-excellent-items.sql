-- Moss, who sells random weapons, stands in Lorencia all the time instead of appearing four times a day in Elbeland.
-- Everything he sells is excellent now, with 1 to 3 random options, and has luck. How good the item itself is, is a matter of luck.
-- He also sells unknown armor. The player chooses the class and the part of the body, only the set and the options are random.
-- That are the 33 new items 13:200 to 13:234, number 200 + 5 * class + part, also in tools/shops/client-items.pl.
-- The prices have to be the same there. They are a bit more than what the items can be sold for on average.
-- The excellent options of the jewelry in the shop (tools/shops/make-shops.pl) are also decided when it is bought.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- In the shop each class has a row, with the parts from left to right. The weapons are at the right side.
-- Magic gladiators have no helms, and fighters have no gloves.
create temp table unknown_armor on commit drop as
select 200 + 5 * c.i + p.i as number, c.class, 7 + p.i as item_group, 16 * c.i + p.i as slot,
  'Unknown ' || c.en || ' ' || p.en || '||de=Unbekannte' || p.de || ' (' || c.de || ')||zh-CN=' || c.zh || '问号' || p.zh as name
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
  (0, 'Helm', 'r Helm', '头盔'),
  (1, 'Armor', ' Rüstung', '铠甲'),
  (2, 'Pants', ' Hose', '护腿'),
  (3, 'Gloves', ' Handschuhe', '护手'),
  (4, 'Boots', ' Stiefel', '靴子')
) p(i, en, de, zh)
where (c.i, p.i) not in ((3, 0), (6, 3));

-- They are like the unknown weapons of the original game.
insert into config."ItemDefinition"
select (jsonb_populate_record(i, jsonb_build_object('Id', '00000080-000d-' || lpad(to_hex(u.number), 4, '0') || '-0000-000000000000', 'Number', u.number, 'Name', u.name, 'Width', 1, 'Height', 2))).*
from config."ItemDefinition" i, unknown_armor u
where i."Group"=13 and i."Number"=71
on conflict ("Id") do nothing;

insert into data."Item" ("Id", "ItemStorageId", "DefinitionId", "ItemSlot", "Durability", "Level", "HasSkill", "SocketCount", "PetExperience")
select ('00001100-01ec-' || lpad(to_hex(u.slot), 4, '0') || '-0000-000000000000')::uuid, m."MerchantStoreId", i."Id", u.slot, 1, 0, false, 0, 0
from unknown_armor u
join config."ItemDefinition" i on i."Group"=13 and i."Number"=u.number
join config."MonsterDefinition" m on m."Number"=492
on conflict ("Id") do nothing;
update data."Item" s
set "ItemSlot"=6 + 24 * (i."Number" - 71)
from config."ItemDefinition" i, config."MonsterDefinition" m
where i."Id"=s."DefinitionId" and i."Group"=13 and i."Number" between 71 and 75 and m."Number"=492 and s."ItemStorageId"=m."MerchantStoreId";

-- Next to the merchant of the jewelry.
insert into config."MonsterSpawnArea"
select (jsonb_populate_record(s, jsonb_build_object('Id', '00000602-01ec-0000-0000-000000000000', 'GameMapId', g."Id",
  'X1', 135, 'X2', 135, 'Y1', 142, 'Y2', 142, 'Direction', 3, 'SpawnTrigger', 0))).*
from config."MonsterSpawnArea" s
join config."MonsterDefinition" m on m."Id"=s."MonsterDefinitionId" and m."Number"=492
join config."GameMapDefinition" g on g."Number"=0
where s."Id" <> '00000602-01ec-0000-0000-000000000000'
limit 1
on conflict ("Id") do nothing;

-- What can be in the unknown items. The last column is the rare weapon, which is announced to all players: about every
-- hundredth item, with 2 or 3 excellent options.
create temp table rewards (good int, item_group int, item_number int, rare bool) on commit drop;
insert into rewards
select k.good, i."Group", i."Number", k.rare
from (values
  (71, 0,  0, 21, false), (71, 0, 24, 25, false), (71, 0, 31, 34, false), (71, 1, 0, 8, false), (71, 2, 0, 5, false), (71, 2, 7, 7, false), (71, 3, 0, 10, false), (71, 3, 11, 11, true),
  (72, 5,  0,  6, false), (72, 5,  8,  9, false), (72, 5, 11, 11, false), (72, 5, 33, 33, true),
  (73, 4,  0,  5, false), (73, 4,  8, 14, false), (73, 4, 16, 17, false), (73, 4, 19, 20, false), (73, 4, 22, 22, false), (73, 4, 24, 24, true),
  (74, 2,  8, 12, false), (74, 2, 15, 15, false), (74, 2, 18, 18, true),
  (75, 5, 14, 18, false), (75, 5, 21, 23, false), (75, 5, 34, 34, true)
) k(good, item_group, first, last, rare)
join config."ItemDefinition" i on i."Group"=k.item_group and i."Number" between k.first and k.last
where i."IsActive" and i."MaximumSockets"=0 and not (i."Group"=0 and i."Number"=19);
insert into rewards
select u.number, i."Group", i."Number", false
from unknown_armor u
join config."CharacterClass" c on c."Number"=u.class
join config."ItemDefinitionCharacterClass" x on x."CharacterClassId"=c."Id"
join config."ItemDefinition" i on i."Id"=x."ItemDefinitionId"
where i."Group"=u.item_group and i."IsActive" and i."DropsFromMonsters" and i."MaximumSockets"=0;

-- "$id" has to be the first property of each object, so this is json and not jsonb.
create temp table reward_groups on commit drop as
select r.good, json_build_object('$id', '', 'MossItemGroup', 13, 'MossItemNumber', r.good,
  'Price', case r.good when 74 then 2000000 end,
  'Rewards', json_build_object('$id', '', '$values', json_agg(
    case when r.rare
      then json_build_object('$id', '', 'ItemGroup', r.item_group, 'ItemNumber', r.item_number, 'Announce', true,
        'Weight', n.common, 'MinimumExcellentOptions', 2, 'MaximumExcellentOptions', 3)
      else json_build_object('$id', '', 'ItemGroup', r.item_group, 'ItemNumber', r.item_number, 'Announce', false)
    end order by r.rare, r.item_group, r.item_number))) reward_group
from rewards r
join (select good, count(*) filter (where not rare) common from rewards group by good) n on n.good=r.good
group by r.good;

update config."PlugInConfiguration"
set "IsActive"=true, "CustomConfiguration"=json_build_object(
  '$id', '',
  'MerchantNumber', 492,
  'Price', 1000000,
  'Defaults', json_build_object('$id', '', 'Weight', 100, 'MinimumLevel', 0, 'MaximumLevel', 0, 'SkillChancePercentage', 100,
    'LuckChancePercentage', 100, 'AdditionalOptionChancePercentage', 25, 'MinimumAdditionalOptionLevel', 1, 'MaximumAdditionalOptionLevel', 3,
    'ExcellentChancePercentage', 100, 'MinimumExcellentOptions', 1, 'MaximumExcellentOptions', 3),
  'RewardGroups', json_build_object('$id', '', '$values', (select json_agg(reward_group order by good) from reward_groups)),
  'PreStartMessageDelay', '00:00:00',
  'TaskDuration', '00:30:00',
  'StartMessage', 'Moss has appeared!||zh-CN=摩斯出现了！',
  'EndMessage', 'Moss has departed!||zh-CN=摩斯离开了！',
  'Timetable', json_build_object('$id', '', '$values', json_build_array()),
  'AllowedServerIds', json_build_object('$id', '', '$values', json_build_array()))::text
where "TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb';

-- The plugin which gives the excellent items of the merchants their random options.
insert into config."PlugInConfiguration" ("Id", "GameConfigurationId", "TypeId", "IsActive")
select 'b0a5c1f3-52d9-4c86-9a3e-6f1b7d2e8c40', "Id", 'b0a5c1f3-52d9-4c86-9a3e-6f1b7d2e8c40', true from config."GameConfiguration"
where not exists (select from config."PlugInConfiguration" where "TypeId"='b0a5c1f3-52d9-4c86-9a3e-6f1b7d2e8c40');
update config."PlugInConfiguration" set "IsActive"=true where "TypeId"='b0a5c1f3-52d9-4c86-9a3e-6f1b7d2e8c40';

select good, count(*) as possible_items, count(*) filter (where rare) as rare from rewards group by good order by good;
commit;
