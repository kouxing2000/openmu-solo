-- One third of the elves among the bots who support the others now spend nearly all their points for energy: they need
-- strength and agility only for one of the light sets, Wind, Spirit or Guardian (BotBuild.IsPureSupporter). Those who exist
-- already spent hundreds of points for agility, and wear heavier sets. This gives the ones of level 100 and above their
-- points back; they spend them again when they come into the game. Each one gets the light set which it likes most, with
-- the levels, the luck and the options of the armor which it replaces. At the next visit in town they buy the jewels which
-- make it excellent or ancient. The bows which they can't hold any longer are replaced by a light one, and a shield in the
-- hand which holds the bow, too. The elves with an AI, the characters of players, and all other bots stay as they are.
-- Can be repeated. A new installation has no such bots, so nothing happens there.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The same as BotStyle.GetHash.
create function pg_temp.bot_hash(name text, topic bigint, value bigint) returns bigint language plpgsql as $$
declare
    hash bigint := 2166136261;
    letter text;
begin
    foreach letter in array string_to_array(name, null) loop
        hash := (((hash # ascii(letter))::numeric * 16777619) % 4294967296)::bigint;
    end loop;
    hash := (((hash # topic)::numeric * 16777619) % 4294967296)::bigint;
    hash := (((hash # value)::numeric * 2654435761) % 4294967296)::bigint;
    hash := (((hash # (hash >> 16))::numeric * 2246822519) % 4294967296)::bigint;
    hash := (((hash # (hash >> 13))::numeric * 3266489917) % 4294967296)::bigint;
    return hash # (hash >> 16);
end $$;

create temporary table elves on commit drop as
select bot."Id", bot."Name", bot."InventoryId", bot."CharacterClassId", level."Value"::int as level,
       case when level."Value" < 150 then 12
            else (select number from generate_series(12, 14) number order by pg_temp.bot_hash(bot."Name", 5, (number << 8) + 7) limit 1) end as set_number
from data."Character" bot
join data."Account" account on account."Id"=bot."AccountId" and account."IsBot"
join config."CharacterClass" class on class."Id"=bot."CharacterClassId" and class."Number" in (8, 10, 11)
cross join lateral (select stat."Value" from data."StatAttribute" stat join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                    where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Level(\||$)') level
where level."Value" >= 100
  and (select sum(ascii(letter)) from unnest(string_to_array(bot."Name", null)) letter) % 2 = 1
  and pg_temp.bot_hash(bot."Name", 3, 0) % 3 = 2;

do $$
begin
    if to_regclass('teammate."TeammateProfile"') is not null then
        delete from elves elf using teammate."TeammateProfile" profile where profile."TeammateName"=elf."Name";
    end if;
end $$;

-- The armor.
create temporary table armor on commit drop as
select item."Id", light."Id" as light_id, light."Durability"::double precision as durability
from elves elf
join data."Item" item on item."ItemStorageId"=elf."InventoryId" and item."ItemSlot" between 2 and 6
join config."ItemDefinition" light on light."Group"=item."ItemSlot"+5 and light."Number"=elf.set_number
where item."DefinitionId"<>light."Id";

update data."Item" item set "DefinitionId"=armor.light_id, "Durability"=armor.durability, "SocketCount"=0
from armor where armor."Id"=item."Id";

delete from data."ItemItemOfItemSet" part using armor where part."ItemId"=armor."Id";

delete from data."ItemOptionLink" link using armor, config."IncreasableItemOption" option
where link."ItemId"=armor."Id" and option."Id"=link."ItemOptionId"
  and not exists (select from config."ItemDefinitionItemOptionDefinition" possible
                  where possible."ItemDefinitionId"=armor.light_id and possible."ItemOptionDefinitionId"=option."ItemOptionDefinitionId");

-- The bows. An elf has as much agility as its set requires at +6 after it became excellent, and the strength for it.
create temporary table bows on commit drop as
select item."Id", light."Id" as light_id, light."Durability"::double precision as durability,
       least(item."Level", greatest(0, (((elf_agility.value - 20) / 3 - light."DropLevel") / 3)::int)) as level
from elves elf
join data."Item" item on item."ItemStorageId"=elf."InventoryId" and item."ItemSlot" in (0, 1)
join config."ItemDefinition" worn on worn."Id"=item."DefinitionId" and not worn."IsAmmunition"
cross join lateral (select 3 * 80 * (case elf.set_number when 12 then 32 when 13 then 44 else 57 end + 25 + 18) / 100 + 20 as value) elf_agility
-- A bow is held in slot 1, with the arrows in slot 0; a crossbow the other way round.
join config."ItemDefinition" light on light."Group"=4 and light."Number"=case item."ItemSlot" when 1 then 5 else 12 end
where (worn."Group"=6 and exists (select from data."Item" ammunition join config."ItemDefinition" definition on definition."Id"=ammunition."DefinitionId" and definition."IsAmmunition"
                                  where ammunition."ItemStorageId"=elf."InventoryId" and ammunition."ItemSlot"=0 and item."ItemSlot"=1))
   or (worn."Group"=4
       and exists (select from config."AttributeRequirement" requirement join config."AttributeDefinition" attribute on attribute."Id"=requirement."AttributeId"
                   where requirement."ItemDefinitionId"=worn."Id" and attribute."Designation" ~ '^Total Agility'
                     and 3 * requirement."MinimumValue" * (worn."DropLevel" + 3 * item."Level") / 100 + 20 > elf_agility.value));

update data."Item" item set "DefinitionId"=bow.light_id, "Durability"=bow.durability, "Level"=bow.level, "SocketCount"=0
from bows bow where bow."Id"=item."Id";

delete from data."ItemOptionLink" link using bows bow, config."IncreasableItemOption" option
where link."ItemId"=bow."Id" and option."Id"=link."ItemOptionId"
  and not exists (select from config."ItemDefinitionItemOptionDefinition" possible
                  where possible."ItemDefinitionId"=bow.light_id and possible."ItemOptionDefinitionId"=option."ItemOptionDefinitionId");

-- The points.
create temporary table points on commit drop as
select stat."Id", elf."Id" as elf_id, stat."Value" - base."BaseValue" as spent, base."BaseValue" as base
from elves elf
join data."StatAttribute" stat on stat."CharacterId"=elf."Id"
join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId" and attribute."Designation" ~ '^Base (Strength|Agility|Vitality|Energy)(\||$)'
join config."StatAttributeDefinition" base on base."CharacterClassId"=elf."CharacterClassId" and base."AttributeId"=stat."DefinitionId"
where stat."Value" > base."BaseValue";

update data."Character" bot set "LevelUpPoints"=bot."LevelUpPoints"+back.sum
from (select elf_id, sum(spent)::int as sum from points group by elf_id) back where back.elf_id=bot."Id";
update data."StatAttribute" stat set "Value"=points.base from points where points."Id"=stat."Id";

select (select count(*) from elves) as elves, (select count(*) from armor) as armor,
       (select count(*) from bows) as bows, (select sum(spent) from points) as points;

commit;
