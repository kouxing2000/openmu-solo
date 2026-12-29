-- Ways to the parts of the ancient sets, which only Chaos Castle gives in the original game.
-- 1. The Jewel of Ancients is a new item, 14:200. It makes a normal item a part of one of its ancient sets.
--    The merchant of the jewels sells it (tools/shops/make-shops.pl).
-- 2. A new merchant next to Moss, number 799, sells unknown set armor. The player chooses the class and the part of the
--    body, and gets a part of an ancient set. Each set which has such a part is equally probable.
--    That are the 33 new items 13:235 to 13:269, number 235 + 5 * class + part.
-- 3. The helm and the boots of the set Karis get the number by which the client knows this set. With the number of the
--    original data, the client shows neither the name nor the options of the set.
-- The prices have to be the same in tools/shops/client-items.pl. Merchants pay for ancient items like for normal ones.
-- After 2026-12-28-unknown-excellent-items.sql, which writes the whole configuration of Moss: run both again if you run that one again.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select '7a4e19c2-83bd-4d05-b6f7-20d9c5e8a314', "Id", 'Jewel of Ancients||zh-CN=套装宝石', '3000000', 0, 0, 0 from config."GameConfiguration"
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula";
insert into config."ItemDefinition"
select (jsonb_populate_record(i, jsonb_build_object('Id', '00000080-000e-00c8-0000-000000000000', 'Number', 200,
  'Name', 'Jewel of Ancients||de=Juwel der Antike||zh-CN=套装宝石', 'PriceDefinitionId', '7a4e19c2-83bd-4d05-b6f7-20d9c5e8a314'))).*
from config."ItemDefinition" i where i."Group"=14 and i."Number"=161
on conflict ("Id") do nothing;

-- In the shop each class has a row, with the parts from left to right.
-- Magic gladiators have no helms, and fighters have no gloves.
create temp table set_armor on commit drop as
select 235 + 5 * c.i + p.i as number, c.class, 7 + p.i as item_group, 16 * c.i + p.i as slot,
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
from config."ItemDefinition" i, set_armor u
where i."Group"=13 and i."Number"=71
on conflict ("Id") do nothing;

-- The merchant is like Moss, whose plugin decides what is bought at every merchant with this kind of window.
insert into data."ItemStorage" ("Id", "Money") values ('00001000-031f-0000-0000-000000000000', 0) on conflict ("Id") do nothing;
insert into config."MonsterDefinition"
select (jsonb_populate_record(m, jsonb_build_object('Id', '00000600-031f-0000-0000-000000000000', 'MerchantStoreId', '00001000-031f-0000-0000-000000000000',
  'Number', 799, 'Designation', 'Ancient sets||de=Antike Sets||zh-CN=远古套装'))).*
from config."MonsterDefinition" m where m."Number"=492
on conflict ("Id") do nothing;
insert into config."MonsterSpawnArea"
select (jsonb_populate_record(s, jsonb_build_object('Id', '00000602-031f-0000-0000-000000000000', 'MonsterDefinitionId', '00000600-031f-0000-0000-000000000000', 'X1', 136, 'X2', 136, 'Y1', 145, 'Y2', 145))).*
from config."MonsterSpawnArea" s where s."Id"='00000602-01ec-0000-0000-000000000000'
on conflict ("Id") do update set "X1"=excluded."X1", "X2"=excluded."X2", "Y1"=excluded."Y1", "Y2"=excluded."Y2";
insert into data."Item" ("Id", "ItemStorageId", "DefinitionId", "ItemSlot", "Durability", "Level", "HasSkill", "SocketCount", "PetExperience")
select ('00001100-031f-' || lpad(to_hex(u.slot), 4, '0') || '-0000-000000000000')::uuid, '00001000-031f-0000-0000-000000000000', i."Id", u.slot, 1, 0, false, 0, 0
from set_armor u
join config."ItemDefinition" i on i."Group"=13 and i."Number"=u.number
on conflict ("Id") do nothing;

update config."ItemOfItemSet" x set "AncientSetDiscriminator"=1
from config."ItemSetGroup" s, config."ItemDefinition" d
where s."Id"=x."ItemSetGroupId" and s."Name" like 'Karis%' and d."Id"=x."ItemDefinitionId" and d."Group" in (7, 11) and d."Number"=13;

-- What can be in the unknown items. An item of two sets counts twice, so that each set has the same chance.
create temp table set_rewards on commit drop as
select u.number as good, i."Group" as item_group, i."Number" as item_number, count(distinct x."ItemSetGroupId") as sets
from set_armor u
join config."CharacterClass" c on c."Number"=u.class
join config."ItemDefinitionCharacterClass" q on q."CharacterClassId"=c."Id"
join config."ItemDefinition" i on i."Id"=q."ItemDefinitionId" and i."Group"=u.item_group and i."IsActive" and i."MaximumSockets"=0
join config."ItemOfItemSet" x on x."ItemDefinitionId"=i."Id" and x."AncientSetDiscriminator">0
group by u.number, i."Group", i."Number";

do $$ begin
  if exists (select from set_armor u where not exists (select from set_rewards r where r.good=u.number)) then
    raise exception 'There is an unknown item without a possible reward.';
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
        where (o.reward_group->>'MossItemNumber')::int not in (select number from set_armor)
        union all
        select 1, r.good, json_build_object('$id', '', 'MossItemGroup', 13, 'MossItemNumber', r.good, 'Price', 2000000,
          'Rewards', json_build_object('$id', '', '$values', json_agg(
            json_build_object('$id', '', 'ItemGroup', r.item_group, 'ItemNumber', r.item_number, 'Announce', false, 'Weight', 100 * r.sets, 'AncientChancePercentage', 100)
            order by r.item_number)))
        from set_rewards r group by r.good
      ) g))
    else e.value end order by e.place)
  from json_each(p."CustomConfiguration"::json) with ordinality e(key, value, place))::text
where p."TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb';

select good, count(*) as possible_items, sum(sets) as possible_sets from set_rewards group by good order by good;
commit;
