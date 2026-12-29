-- The merchants take back all jewelry, pets and small wings which they sell. In the original game only the cash shop had
-- some of them, and nobody could get rid of them: a worn out one can't be repaired, and some can't even be dropped.
-- The Wizard's Ring was bound to its character, which only allowed to sell it when it was worn out.
-- The game client has its own rules for that, see tools/shops/client-items.pl. Can be repeated.
-- Only for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

update config."ItemDefinition" d set "IsSellableToNpc"=true
where not d."IsSellableToNpc" and d."ItemSlotId" is not null and exists (
  select 1 from data."Item" i join config."MonsterDefinition" m on m."MerchantStoreId"=i."ItemStorageId"
  where i."DefinitionId"=d."Id");

update config."ItemDefinition" set "IsBoundToCharacter"=false where "Group"=13 and "Number"=20;

select "Group", "Number", split_part("Name", '||', 1) as name, "IsSellableToNpc", "IsBoundToCharacter"
from config."ItemDefinition"
where ("Group"=13 and "Number" in (20, 64, 65, 76, 80, 106, 107, 109, 110, 111, 112, 113, 114, 115, 122, 123))
   or ("Group"=12 and "Number" between 130 and 135)
order by 1, 2;
commit;
