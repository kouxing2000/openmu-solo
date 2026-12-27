-- Monsters drop no gear anymore, only potions, jewels, money, and what events and quests need, because the
-- merchants sell all gear. More money: 70 % instead of 50 % of the kills, and twice the amount (2.8 times in total).
-- Five companions per 20 levels for the teams, up to level 240.
-- Made on 2026-12-26, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The flag "DropsFromMonsters" of the items stays, because the bots use it to tell normal from special gear.
update config."DropItemGroup" set "Chance"=0
where "ItemType" in (2,3) and ("Description" like 'The common drop item group for random items%' or "Description" like 'The common drop item group for random excellent items%');

update config."DropItemGroup" set "Chance"=0.7 where "ItemType"=5 and "Description" like 'The common money drop item group%';
update config."ConstValueAttribute" set "Value"=2 where "DefinitionId"='d84d1a5c-3a56-4cb9-8dd4-158afd4d1edb' and "CharacterClassId" is null;

-- Potions which fit the level of the monster.
create temp table potion_group(id uuid, description text, min_level int, max_level int, numbers int[]) on commit drop;
insert into potion_group values
  ('0a6f0c10-2612-4e26-9a01-000000000001', 'Small potions||zh-CN=小瓶药水', 1, 24, '{0,1,4}'),
  ('0a6f0c10-2612-4e26-9a01-000000000002', 'Medium potions||zh-CN=中瓶药水', 25, 44, '{2,5}'),
  ('0a6f0c10-2612-4e26-9a01-000000000003', 'Large potions||zh-CN=大瓶药水', 45, null, '{3,6}');
insert into config."DropItemGroup" ("Id","GameConfigurationId","Description","Chance","MinimumMonsterLevel","MaximumMonsterLevel","ItemType")
  select p.id, c."Id", p.description, 0.12, p.min_level, p.max_level, 0 from potion_group p, config."GameConfiguration" c
  on conflict ("Id") do nothing;
insert into config."DropItemGroupItemDefinition" ("DropItemGroupId","ItemDefinitionId")
  select p.id, i."Id" from potion_group p join config."ItemDefinition" i on i."Group"=14 and i."Number"=any(p.numbers)
  on conflict do nothing;
insert into config."GameMapDefinitionDropItemGroup" ("GameMapDefinitionId","DropItemGroupId")
  select m."Id", p.id from potion_group p, config."GameMapDefinition" m
  on conflict do nothing;

update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"CompanionMaximumLevel": 240}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
