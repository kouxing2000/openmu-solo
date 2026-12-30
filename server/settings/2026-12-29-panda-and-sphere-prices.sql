-- Five more goods which were almost free, see 2026-12-29-fairer-shop-prices.sql:
--                                                        before           now
--   Sphere (4), (5)                                         100     2,800,000, 3,400,000    (the third one costs 2,300,000)
--   Panda, for 50 % more experience                       3,000     1,000,000
--   Panda and Skeleton Transformation Ring         3,000, 6,000     1,000,000
-- The client needs the same prices: tools/shops/client-items.pl. Can be repeated.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary table new_price (id uuid, name text, formula text, "group" integer, numbers integer[]) on commit drop;
insert into new_price values
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a10', 'Sphere (4)||zh-CN=光之石（4阶）', '2800000', 12, '{73}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a11', 'Sphere (5)||zh-CN=光之石（5阶）', '3400000', 12, '{74}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a12', 'Panda and transformation rings||zh-CN=熊猫和变身指环', '1000000', 13, '{76,80,122}');
insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select p.id, c."Id", p.name, p.formula, 0, 0, 0 from new_price p, config."GameConfiguration" c
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula";
update config."ItemDefinition" i set "PriceDefinitionId"=p.id from new_price p where i."Group"=p."group" and i."Number"=any(p.numbers);

do $$ begin
  if (select count(*) from config."ItemDefinition" i join new_price p on p.id=i."PriceDefinitionId") <> 5 then
    raise exception 'Not all goods were found.';
  end if;
end $$;

commit;
