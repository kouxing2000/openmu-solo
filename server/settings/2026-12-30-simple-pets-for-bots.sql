-- The bots wear only the simple pets: fighters an Imp, and the elves who support the others a Guardian Angel.
-- The ones which do more (Demon, Pet Skeleton, Spirit of Guardian, Panda, Unicorn) are left to the players.
-- What the bots buy is decided in BotPetHandler.cs. This changes what they already have; those who are too young for the
-- simple pet lose theirs, and buy it as soon as they can wear it. The items of players stay as they are. Can be repeated.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary table strong_pets on commit drop as
select item."Id", simple."Id" as simple_id, simple."Durability",
       coalesce((select max(stat."Value") from data."StatAttribute" stat
                 join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                 where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Level(\||$)'), 0)
         >= (select max(requirement."MinimumValue") from config."AttributeRequirement" requirement
             where requirement."ItemDefinitionId"=simple."Id") as is_old_enough
from data."Item" item
join data."Character" bot on bot."InventoryId"=item."ItemStorageId"
join data."Account" account on account."Id"=bot."AccountId" and account."IsBot"
join config."ItemDefinition" strong on strong."Id"=item."DefinitionId" and strong."Group"=13 and strong."Number" in (64, 65, 80, 106, 123)
join config."ItemDefinition" simple on simple."Group"=13 and simple."Number"=case strong."Number" when 65 then 0 else 1 end;

update data."Item" item set "DefinitionId"=pet.simple_id, "Durability"=pet."Durability"
from strong_pets pet where pet."Id"=item."Id" and pet.is_old_enough;
delete from data."Item" item using strong_pets pet where pet."Id"=item."Id" and not pet.is_old_enough;

commit;
