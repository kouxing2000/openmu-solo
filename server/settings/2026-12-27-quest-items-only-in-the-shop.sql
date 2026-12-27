-- Monsters don't drop the items of the class change quests (level 150, 220 and 380) anymore. The merchant
-- "活动门票·任务物品" sells them, see tools/shops/make-shops.pl. A quest still needs its items.
-- Made on 2026-12-27, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

update config."DropItemGroup" set "Chance"=0
where "Id" in (
  select r."DropItemGroupId"
  from config."QuestItemRequirement" r join config."ItemDefinition" i on i."Id"=r."ItemId"
  where i."Group"=14 and i."Number" in (23, 24, 25, 26, 65, 66, 67, 68));

commit;
