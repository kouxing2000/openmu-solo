-- Wings for a tenth of the original price, for buying, selling and repairing. A player earns about 115 million zen up to
-- level 200, but the wings for level 180 cost more than twice as much. The shops sell them with luck and +12:
--                                        before           now
--   first wings                     263,150,000    26,315,000
--   second and third wings          413,368,700    41,336,800
-- The small wings and the capes of the lord and the fighter have other prices, which stay.
-- The chance of the craftings which use up first wings depends on their price, so its divisor becomes a tenth, too.
-- The client calculates the same: WingPriceDivisor in ZzzInfomation.h of patches/mumain. Can be repeated.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select '6f2a9c14-83de-4b57-9a0e-d51c7e3b48f2', "Id", 'Wings||zh-CN=翅膀', 'automaticPrice / 10', 0, 31, 0   -- 31: all options count
from config."GameConfiguration"
on conflict ("Id") do update set "BasePriceFormula"=excluded."BasePriceFormula", "Modifiers"=excluded."Modifiers";

create temporary table wing on commit drop as
select "Id" from config."ItemDefinition"
where "Group"=12 and ("Number" between 0 and 6 or "Number" between 36 and 43 or "Number"=50);

update config."ItemDefinition" set "PriceDefinitionId"='6f2a9c14-83de-4b57-9a0e-d51c7e3b48f2' where "Id" in (select "Id" from wing);

update config."ItemCraftingRequiredItem" r set "NpcPriceDivisor"=400000
where r."NpcPriceDivisor"=4000000 and exists (
  select 1 from config."ItemCraftingRequiredItemItemDefinition" i
  where i."ItemCraftingRequiredItemId"=r."Id" and i."ItemDefinitionId" in (select "Id" from wing));

do $$ begin
  if (select count(*) from wing) <> 16 then
    raise exception 'Not all wings were found.';
  end if;
  if (select count(distinct r."Id") from config."ItemCraftingRequiredItem" r
      join config."ItemCraftingRequiredItemItemDefinition" i on i."ItemCraftingRequiredItemId"=r."Id"
      where r."NpcPriceDivisor"=400000 and i."ItemDefinitionId" in (select "Id" from wing)) <> 2 then
    raise exception 'The craftings with first wings were not found.';
  end if;
end $$;

commit;
