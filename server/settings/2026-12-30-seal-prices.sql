-- The Seal of Healing (50 % more experience) and the Seal of Divinity (50 % more drops) cost 50,000 instead of 100.
-- The Seal of Wealth, which gives more experience and more drops, costs 100,000, see 2026-12-29-fairer-shop-prices.sql.
-- The client needs the same prices: tools/shops/client-items.pl. Can be repeated.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select 'b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a13', "Id", 'Seals of Healing and Divinity||zh-CN=治疗印章和神力印章', '50000', 0, 0, 0 from config."GameConfiguration"
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula";
update config."ItemDefinition" set "PriceDefinitionId"='b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a13' where "Group"=13 and "Number" in (62, 63);

do $$ begin
  if (select count(*) from config."ItemDefinition" where "PriceDefinitionId"='b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a13') <> 2 then
    raise exception 'Not both seals were found.';
  end if;
end $$;

commit;
