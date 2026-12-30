-- The Cape of Lord absorbs as much damage as the client describes: 10 %, and 1 % more for each level, so 25 % at +15.
-- Before, it got 2 % for each level and absorbed 40 %, more than all other second wings.
-- The Cape of Fighter keeps the 2 %, its description has them.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

insert into config."ItemLevelBonusTable" ("Id", "GameConfigurationId", "Name", "Description")
select 'b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a02', "Id", 'Wing absorb (Cape of Lord)||zh-CN=王者披风伤害吸收', 'The absorbed damage per item level of the Cape of Lord, 1 % for each level.'
from config."GameConfiguration" on conflict ("Id") do nothing;
delete from config."LevelBonus" where "ItemLevelBonusTableId"='b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a02';
insert into config."LevelBonus" ("Id", "ItemLevelBonusTableId", "Level", "AdditionalValue")
select gen_random_uuid(), 'b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a02', level, -0.01 * level from generate_series(1, 15) level;
update config."ItemBasePowerUpDefinition" b set "BonusPerLevelTableId"='b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a02'
from config."ItemDefinition" i, config."AttributeDefinition" a
where b."ItemDefinitionId"=i."Id" and i."Group"=13 and i."Number"=30
  and b."TargetAttributeId"=a."Id" and split_part(a."Designation", '||', 1)='Damage Receive Multiplier';

commit;
