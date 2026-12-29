-- Lower prices of the jewels for +15, +28 and excellent options. Up to level 200, a player earns about 115 million zen,
-- so one item for 68 million was too much. Now it's 16.25 million: 6 Bless, 9 Soul, 4 Life and 1 Excellence.
--                  before        now
--   Bless          1,000,000    500,000
--   Soul           3,000,000    750,000
--   Life           5,000,000  1,000,000
--   Excellence    15,000,000  2,500,000
--   Renewal        5,000,000  1,000,000
-- The packed jewels cost as much as the single ones. The others keep their price, see 2026-12-27-jewel-prices.sql.
-- The client needs the same prices: tools/shops/client-items.pl.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary table jewel_price (name text, price integer, is_packed boolean) on commit drop;
insert into jewel_price values
  ('Jewel of Bless', 500000, false), ('Packed Jewel of Bless', 500000, true),
  ('Jewel of Soul', 750000, false), ('Packed Jewel of Soul', 750000, true),
  ('Jewel of Life', 1000000, false), ('Packed Jewel of Life', 1000000, true),
  ('Jewel of Excellence', 2500000, false), ('Jewel of Renewal', 1000000, false);

update config."ItemPriceDefinition" d
set "BasePriceFormula" = case when p.is_packed then '(level + 1) * ' || p.price || ' * 10' else p.price::text end
from jewel_price p where split_part(d."Name", '||', 1) = p.name;

do $$ begin
  if (select count(*) from config."ItemPriceDefinition" d join jewel_price p on split_part(d."Name", '||', 1) = p.name) <> 8 then
    raise exception 'Not all prices of the jewels were found.';
  end if;
end $$;

commit;
