-- How far items can be upgraded with jewels, and the two jewels for excellent options.
-- 1. The Jewel of Soul raises an item level by level up to +15 instead of +9.
-- 2. The Jewel of Life raises the additional option up to level 7, which is +28 (shields: +35), instead of level 4.
--    Jewelry keeps its 3 levels.
-- 3. The unused item "Jewel of Elevation" makes an item excellent, with one to three random options.
-- 4. The unused item "Jewel of Extension" replaces these options by other random ones.
--    Both get a new name and a price, and can be sold.
-- The client needs the same values: tools/shops/client-items.pl.
-- Made on 2026-12-27, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The text is changed in place: jsonb would sort the properties, but the server needs "$id" as the first one.
update config."PlugInConfiguration"
set "CustomConfiguration" = regexp_replace("CustomConfiguration", '"MaximumLevel":\s*\d+', '"MaximumLevel": 14')
where "TypeId"='a76cda49-1c56-401a-96d1-294d9a68a7b9';

do $$ begin
  if not exists (select from config."PlugInConfiguration"
    where "TypeId"='a76cda49-1c56-401a-96d1-294d9a68a7b9' and "CustomConfiguration" like '%"MaximumLevel": 14%') then
    raise exception 'The configuration of the Jewel of Soul was not found.';
  end if;
end $$;

create temporary table new_level on commit drop as
select o."Id" option_id, level, p."TargetAttributeId" attribute_id, v4."AggregateType" aggregate_type, l4."RequiredItemLevel" required_level,
  (v4."Value"::text::numeric + (level - 4) * (v4."Value"::text::numeric - v3."Value"::text::numeric))::real as value,
  gen_random_uuid() level_id, gen_random_uuid() power_up_id, gen_random_uuid() value_id
from config."IncreasableItemOption" o
join config."ItemOptionOfLevel" l4 on l4."IncreasableItemOptionId"=o."Id" and l4."Level"=4
join config."PowerUpDefinition" p on p."Id"=l4."PowerUpDefinitionId"
join config."PowerUpDefinitionValue" v4 on v4."Id"=p."BoostId"
join config."ItemOptionOfLevel" l3 on l3."IncreasableItemOptionId"=o."Id" and l3."Level"=3
join config."PowerUpDefinition" p3 on p3."Id"=l3."PowerUpDefinitionId"
join config."PowerUpDefinitionValue" v3 on v3."Id"=p3."BoostId"
cross join generate_series(5, 7) level
where o."OptionTypeId"='f193f91e-86d7-4456-add8-a3667e731303'
  and not exists (select from config."ItemOptionOfLevel" x where x."IncreasableItemOptionId"=o."Id" and x."Level"=level);

insert into config."PowerUpDefinitionValue" ("Id", "Value", "AggregateType")
select value_id, value, aggregate_type from new_level;
insert into config."PowerUpDefinition" ("Id", "TargetAttributeId", "BoostId")
select power_up_id, attribute_id, value_id from new_level;
insert into config."ItemOptionOfLevel" ("Id", "PowerUpDefinitionId", "IncreasableItemOptionId", "Level", "RequiredItemLevel")
select level_id, power_up_id, option_id, level, required_level from new_level;

-- The two jewels for excellent options. Both items exist in the original game, but do nothing there.
create temporary table excellence_jewel (number integer, price_id uuid, price text, english text, german text, chinese text) on commit drop;
insert into excellence_jewel values
  (161, 'e8c1a5d2-6b0f-4f3e-9a57-1d4b7c92f0e6', '15000000', 'Jewel of Excellence', 'Juwel der Exzellenz', '卓越宝石'),
  (160, '3d97b0f4-28ce-4a61-b7f5-c06e1a8d5923', '5000000', 'Jewel of Renewal', 'Juwel der Erneuerung', '刷新卓越属性');

insert into config."ItemPriceDefinition" ("Id", "GameConfigurationId", "Name", "BasePriceFormula", "QuantityScaling", "Modifiers", "SellingPriceRounding")
select j.price_id, i."GameConfigurationId", j.english || '||zh-CN=' || j.chinese, j.price, 0, 0, 0
from excellence_jewel j join config."ItemDefinition" i on i."Group"=14 and i."Number"=j.number
on conflict ("Id") do update set "Name"=excluded."Name", "BasePriceFormula"=excluded."BasePriceFormula";
update config."ItemDefinition" i
set "Name"=j.english || '||de=' || j.german || '||zh-CN=' || j.chinese, "PriceDefinitionId"=j.price_id,
    "IsDroppable"=true, "IsSellableToNpc"=true, "IsPersonalStoreSellable"=true
from excellence_jewel j where i."Group"=14 and i."Number"=j.number;

commit;
