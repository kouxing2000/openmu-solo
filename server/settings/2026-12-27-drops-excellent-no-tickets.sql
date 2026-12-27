-- Monsters drop excellent gear again (5 % of the kills, 500 times the default, from monster level 25), but still no
-- normal gear.
-- They don't drop anymore what the merchants sell: the tickets of the events and their parts, the parts of wings,
-- pets and the Fenrir, and the pets themselves. What is left: excellent gear, potions, jewels, money and the items of
-- the quests. The boxes and the rewards of the events stay as they are.
-- Made on 2026-12-27, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

update config."DropItemGroup" set "Chance"=0.05
where "ItemType"=2 and "Description" like 'The common drop item group for random excellent items%';

create temp table sold_drop(item_group int, item_number int) on commit drop;
insert into sold_drop values
  (14, 17), (14, 18),           -- Devil's Eye and Key: the tickets of the Devil Square are sold
  (13, 16), (13, 17),           -- Scroll of Archangel and Blood Bone: the cloaks for the Blood Castle are sold
  (13, 49), (13, 50),           -- Old Scroll and Illusion Sorcerer Covenant: the scrolls for the Illusion Temple are sold
  (14, 29),                     -- Symbol of Kundun, for Kalima
  (14, 101),                    -- Suspicious Scrap of Paper, for the Fortress of Imperial Guardian
  (14, 110),                    -- Sign of Dimensions: the free ticket of the Doppelganger is sold
  (13, 14), (13, 52),           -- Loch's Feather, Crest of Monarch and Flame of Condor, for wings
  (13, 31),                     -- Spirits of the Dark Horse and the Dark Raven
  (13, 32), (13, 33), (13, 34); -- Splinter of Armor, Bless of Guardian and Claw of Beast, for the Fenrir

-- Just the groups which the monsters of a map use. The boxes belong to a monster or an item.
update config."DropItemGroup" g set "Chance"=0
where g."ItemType"=0
  and exists (select 1 from config."GameMapDefinitionDropItemGroup" x where x."DropItemGroupId"=g."Id")
  and exists (select 1 from config."DropItemGroupItemDefinition" d where d."DropItemGroupId"=g."Id")
  and not exists (
    select 1 from config."DropItemGroupItemDefinition" d
      join config."ItemDefinition" i on i."Id"=d."ItemDefinitionId"
      left join sold_drop s on s.item_group=i."Group" and s.item_number=i."Number"
    where d."DropItemGroupId"=g."Id" and s.item_group is null);

-- Guardian Angel, Imp and Horn of Uniria are in the group of the jewels. Its chance is divided by its items, so
-- it goes down by the same share: each jewel stays as frequent as before (from monster level 28, which drops all of them).
with removed as (
  delete from config."DropItemGroupItemDefinition" d using config."DropItemGroup" g, config."ItemDefinition" i
  where g."Id"=d."DropItemGroupId" and i."Id"=d."ItemDefinitionId"
    and g."ItemType"=6 and g."Description" like 'The jewels drop item group%' and i."Group"=13 and i."Number" in (0, 1, 2)
  returning d."DropItemGroupId")
update config."DropItemGroup" g
set "Chance"=g."Chance" * (1 - r.removed / (select count(*) from config."DropItemGroupItemDefinition" d where d."DropItemGroupId"=g."Id")::float8)
from (select "DropItemGroupId", count(*)::float8 as removed from removed group by 1) r
where g."Id"=r."DropItemGroupId";

commit;
