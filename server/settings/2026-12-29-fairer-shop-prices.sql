-- Prices which fit together. Some goods cost far more than what they are made of or than better ones, and strong things for
-- everybody cost next to nothing, because the original game sold them only in the cash shop:
--                                                        before           now
--   first wings, with luck and +12                   26,315,000     5,980,600
--   second wings, with luck and +12                  41,336,800    14,763,100    (the third ones keep their price)
--   Fruits                                           33,000,000     5,000,000
--   10 Potions of Bless / Soul, for the siege         9,000,000     1,000,000    / 4,500,000 before
--   Spirit of the Dark Horse / Dark Raven            30,000,000     1,000,000    / 15,000,000 before, 500,000 now
--   Loch's Feather +1, for the capes                  7,500,000     1,000,000
--   Jewel of Creation / Guardian                      5,000,000     2,000,000    / 10,000,000 before, 3,000,000 now
--   Horn of Fenrir                                      150,000    15,000,000    (making one costs about 13,600,000)
--   small wings and capes                                   240       500,000
--   Demon, Spirit of Guardian, Pet Skeleton               3,000     3,000,000
--   Wizard's Ring, Lethal Wizard's Ring             30,000, 100     3,000,000
--   Seed Spheres (3), (4), (5)                       100..6,900     1,000,000, 2,000,000, 3,000,000
--   scrolls and elixirs which strengthen, seals           100       100,000
--   50 elite potions                                       100        20,000
-- Follows 2026-12-29-cheaper-wings.sql, which can't be repeated afterwards. This one can be repeated.
-- The client needs the same prices: tools/shops/client-items.pl, and for the wings, the potions, the spirits, the feather and
-- the Wizard's Ring the changed ItemValue in patches/mumain.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The prices of goods which have a definition of their own.
create temporary table own_price (name text, formula text) on commit drop;
insert into own_price values
  ('Fruits', '5000000'), ('Jewel of Creation', '2000000'), ('Packed Jewel of Creation', '(level + 1) * 2000000 * 10'),
  ('Jewel of Guardian', '3000000'), ('Packed Jewel of Guardian', '(level + 1) * 3000000 * 10'),
  ('Horn of Fenrir', '15000000'), ('Small wings and capes', '500000'), ('Siege Potion', '100000');
-- 0: the price is rounded like the others, and a worn item brings less.
update config."ItemPriceDefinition" d set "BasePriceFormula"=p.formula, "SellingPriceRounding"=0
from own_price p where split_part(d."Name", '||', 1)=p.name;

-- Some have a price for each level.
create temporary table level_price (name text, level integer, price integer) on commit drop;
insert into level_price values
  ('Loch''s Feather', 1, 1000000), ('Spirit', 0, 1000000), ('Spirit', 1, 500000), ('Siege Potion', 0, 100000), ('Wizard''s Ring', 0, 3000000);
update config."ItemLevelPrice" l set "Price"=p.price
from level_price p join config."ItemPriceDefinition" d on split_part(d."Name", '||', 1)=p.name
where l."ItemPriceDefinitionId"=d."Id" and l."Level"=p.level;

-- The others get a new definition. Quantity 1: the price is the one of a single piece.
create temporary table new_price (id uuid, name text, formula text, quantity integer, modifiers integer, "group" integer, numbers integer[]) on commit drop;
insert into new_price values
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a01', 'First wings||zh-CN=一代翅膀', 'automaticPrice / 44', 0, 31, 12, '{0,1,2,41}'),   -- 31: all options count
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a02', 'Second wings||zh-CN=二代翅膀', 'automaticPrice / 28', 0, 31, 12, '{3,4,5,6,42}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a03', 'Seed Spheres (3)||zh-CN=荧光宝石（3阶）', '1000000', 0, 0, 12, '{112,113,114,115,116,117}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a04', 'Seed Spheres (4)||zh-CN=荧光宝石（4阶）', '2000000', 0, 0, 12, '{118,119,120,121,122,123}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a05', 'Seed Spheres (5)||zh-CN=荧光宝石（5阶）', '3000000', 0, 0, 12, '{124,125,126,127,128,129}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a06', 'Strong pets and rings||zh-CN=强力宠物和指环', '3000000', 0, 0, 13, '{64,65,107,123}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a07', 'Seals of experience||zh-CN=经验印章', '100000', 0, 0, 13, '{43,44,93,94}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a08', 'Scrolls and elixirs||zh-CN=增益卷轴和秘药', '100000', 0, 0, 14, '{72,73,74,75,76,77,78,79,80,81,82,97,98,140}'),
  ('b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a09', 'Elite potions||zh-CN=精华药水', '400', 1, 0, 14, '{70,71,94,133}');
insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select p.id, c."Id", p.name, p.formula, p.quantity, p.modifiers, 0 from new_price p, config."GameConfiguration" c
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula",
  "QuantityScaling"=excluded."QuantityScaling", "Modifiers"=excluded."Modifiers";
update config."ItemDefinition" i set "PriceDefinitionId"=p.id from new_price p where i."Group"=p."group" and i."Number"=any(p.numbers);

-- The chance of the craftings which use up first wings depends on their price, so the divisor follows: 4,000,000 / 44.
update config."ItemCraftingRequiredItem" r set "NpcPriceDivisor"=90909
where r."NpcPriceDivisor"=400000 and exists (
  select 1 from config."ItemCraftingRequiredItemItemDefinition" i join config."ItemDefinition" d on d."Id"=i."ItemDefinitionId"
  where i."ItemCraftingRequiredItemId"=r."Id" and d."PriceDefinitionId"='b0c4a7d1-5e2f-4c38-8a61-1f7d3e9b2a01');

do $$ begin
  if (select count(*) from config."ItemPriceDefinition" d join own_price p on split_part(d."Name", '||', 1)=p.name) <> 8 then
    raise exception 'Not all prices were found.';
  end if;
  if (select count(*) from config."ItemLevelPrice" l join config."ItemPriceDefinition" d on d."Id"=l."ItemPriceDefinitionId"
      join level_price p on split_part(d."Name", '||', 1)=p.name and p.level=l."Level" and p.price=l."Price") <> 5 then
    raise exception 'Not all prices for the levels were found.';
  end if;
  if (select count(*) from config."ItemDefinition" i join new_price p on p.id=i."PriceDefinitionId")
      <> (select sum(cardinality(numbers)) from new_price) then
    raise exception 'Not all goods were found.';
  end if;
  if (select count(*) from config."ItemCraftingRequiredItem" where "NpcPriceDivisor"=90909) <> 2 then
    raise exception 'The craftings with first wings were not found. Was 2026-12-29-cheaper-wings.sql executed?';
  end if;
end $$;

commit;
