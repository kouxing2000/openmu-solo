-- Lower prices of the jewels, so that upgrading is something to save for, but which a player can pay from hunting.
-- A player earns about 15 million zen up to level 100, 115 million up to 200 and 530 million up to 300; an hour of
-- hunting brings about 20 million at level 300. With these prices, an item from the shop costs 68 million for
-- +15, +28 and excellent (before: 318 million).
--                  before        now
--   Chaos            810,000    500,000
--   Bless          9,000,000  1,000,000
--   Soul           6,000,000  3,000,000
--   Life          45,000,000  5,000,000
--   Creation      36,000,000  5,000,000
--   Guardian      60,000,000 10,000,000
-- The packed jewels cost as much as the single ones. The Jewel of Excellence and the "reroll" jewel are in *-upgrades.sql.
-- The client needs the same prices: tools/shops/client-items.pl.
-- Made on 2026-12-27, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary table jewel_price (name text, price integer) on commit drop;
insert into jewel_price values
  ('Chaos', 500000), ('Bless', 1000000), ('Soul', 3000000), ('Life', 5000000), ('Creation', 5000000), ('Guardian', 10000000);

update config."ItemPriceDefinition" d set "BasePriceFormula" = p.price::text
from jewel_price p where split_part(d."Name", '||', 1) = 'Jewel of ' || p.name;
update config."ItemPriceDefinition" d set "BasePriceFormula" = '(level + 1) * ' || p.price || ' * 10'
from jewel_price p where split_part(d."Name", '||', 1) = 'Packed Jewel of ' || p.name;

do $$ begin
  if (select count(*) from config."ItemPriceDefinition" d join jewel_price p
      on split_part(d."Name", '||', 1) in ('Jewel of ' || p.name, 'Packed Jewel of ' || p.name)) <> 12 then
    raise exception 'Not all prices of the jewels were found.';
  end if;
end $$;

commit;
