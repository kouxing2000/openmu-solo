-- Monsters don't drop skill books, orbs and crystals anymore: the merchants of tools/shops sell all of them.
-- They came from the group of the excellent items, which takes any item that can drop, even one which can't be excellent.
-- So nothing drops at random anymore which can't be excellent. That's also true for pets, spheres and the like, which got
-- into it the same way. Potions and jewels have groups of their own, which name their items, so they drop as before.
-- Made on 2026-12-28, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temp table not_excellent on commit drop as
select i."Id", i."Group", i."Number", i."Name", i."SkillId"
from config."ItemDefinition" i
where i."DropsFromMonsters" and i."Group">=12 and not exists (
  select 1 from config."ItemDefinitionItemOptionDefinition" x
    join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=x."ItemOptionDefinitionId"
    join config."ItemOptionType" t on t."Id"=o."OptionTypeId"
  where x."ItemDefinitionId"=i."Id" and t."Name"::text like 'Excellent%');

update config."ItemDefinition" i set "DropsFromMonsters"=false from not_excellent n where n."Id"=i."Id";
select count(*) as items, count("SkillId") as skill_items from not_excellent;
commit;
