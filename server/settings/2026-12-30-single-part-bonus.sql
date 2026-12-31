-- Gives each part of the 11 new sets (2026-12-30-new-sets.sql) a bonus of its own, which it has without the others, like the
-- "+5 vitality" of the original sets. All parts of a set have the same one, with a lower or a higher value at random:
--   Assault                 double damage chance                          1 % or 2 %
--   Precision               excellent damage chance                       3 % or 5 %
--   Bulwark                 reflected damage                              3 % or 5 %
--   Vigor                   chance to get all health back when hit        1 % or 2 %
--   the seven large sets    chance to ignore the defense                  1 % or 2 %
-- The parts which players made before get it, too. The sets still don't drop: their options are "added randomly" with a
-- chance of 0, and by that the server knows it (DropRules.IsDroppableAncientSet).
-- The sets which came later than this file (none now) need it again.
-- See docs/新套装方案.md. The client needs the same: run tools/shops/client-items.pl after this file.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temp table bonus on commit drop as
select b.*, md5('single part bonus ' || b.key)::uuid as option_id, md5('single part bonus definition ' || b.key)::uuid as definition_id
from (values
  ('double damage',  '2b8a03e6-1cc2-48a0-8633-3f36e17050f4'::uuid, 0.01, 0.02, 50, 50, 'Double Damage Chance', '双倍伤害几率'),
  ('excellent',      '577ae8d4-d9e5-4a1f-9a69-45d1a2519eee', 0.03, 0.05, 51, 51, 'Excellent Damage Chance', '卓越一击率'),
  ('reflection',     '1535a2fb-6094-48b8-8578-086ba166a0f7', 0.03, 0.05, 52, 52, 'Damage Reflection', '伤害反射'),
  ('recovery',       '3ca72c07-9c2c-4fc5-8bcb-9bd737f83664', 0.01, 0.02, 53, 53, 'Full Health Recovery Chance', '恢复全部生命几率'),
  ('ignore defense', '56bdc72e-9d37-4eda-8ac8-9e12473966fc', 0.01, 0.02, 54, 60, 'Defense Ignore Chance', '无视防御几率')
) b(key, attribute_id, low, high, first_set, last_set, en, zh);
create temp table bonus_level on commit drop as
select b.key, b.option_id, b.attribute_id, l.level, case l.level when 1 then b.low else b.high end as value
from bonus b cross join (values (1), (2)) l(level);
create temp table bonus_set on commit drop as
select b.option_id, g."Id" as set_id, g."OptionsId" as options_id
from bonus b cross join lateral generate_series(b.first_set, b.last_set) n
join config."ItemSetGroup" g on g."Id"=('00000092-' || lpad(to_hex(n + 50), 4, '0') || '-0001-0000-000000000000')::uuid;
do $$ begin
  if (select count(*) from bonus_set) <> 11 then raise exception 'Run 2026-12-30-new-sets.sql first.'; end if;
  if exists (select from bonus b where not exists (select from config."AttributeDefinition" a where a."Id"=b.attribute_id)) then raise exception 'There is an attribute which the game does not have.'; end if;
end $$;

insert into config."ItemOptionDefinition" ("Id", "GameConfigurationId", "Name", "AddsRandomly", "AddChance", "MaximumOptionsPerItem")
select b.definition_id, g."Id", 'Ancient Bonus of ' || b.en || '||zh-CN=套装单件' || b.zh, false, 0, 1
from bonus b, config."GameConfiguration" g
on conflict ("Id") do update set "Name"=excluded."Name";
insert into config."PowerUpDefinitionValue" ("Id", "Value", "AggregateType")
select md5('single part bonus value ' || l.key || l.level)::uuid, l.value, 0 from bonus_level l
on conflict ("Id") do update set "Value"=excluded."Value";
insert into config."PowerUpDefinition" ("Id", "TargetAttributeId", "BoostId")
select md5('single part bonus boost ' || l.key || l.level)::uuid, l.attribute_id, md5('single part bonus value ' || l.key || l.level)::uuid from bonus_level l
union all
select md5('single part bonus boost ' || b.key)::uuid, b.attribute_id, null from bonus b
on conflict ("Id") do nothing;
insert into config."IncreasableItemOption"
select (jsonb_populate_record(t, jsonb_build_object('Id', b.option_id, 'ItemOptionDefinitionId', b.definition_id,
  'PowerUpDefinitionId', md5('single part bonus boost ' || b.key)::uuid))).*
from bonus b
join config."IncreasableItemOption" t on t."Id"='00000088-0030-76e4-0000-000000000000'   -- the vitality of the original sets as the template
on conflict ("Id") do nothing;
insert into config."ItemOptionOfLevel"
select (jsonb_populate_record(t, jsonb_build_object('Id', md5('single part bonus level ' || l.key || l.level)::uuid, 'IncreasableItemOptionId', l.option_id,
  'PowerUpDefinitionId', md5('single part bonus boost ' || l.key || l.level)::uuid))).*
from bonus_level l
join config."ItemOptionOfLevel" t on t."IncreasableItemOptionId"='00000088-0030-76e4-0000-000000000000' and t."Level"=l.level
on conflict ("Id") do nothing;

update config."ItemOfItemSet" p set "BonusOptionId"=s.option_id
from bonus_set s where p."ItemSetGroupId"=s.set_id and p."BonusOptionId" is distinct from s.option_id;
update config."ItemOptionDefinition" o set "AddsRandomly"=true, "AddChance"=0
from bonus_set s where o."Id"=s.options_id;

-- The parts which exist already.
insert into data."ItemOptionLink" ("Id", "ItemOptionId", "ItemId", "Level", "Index")
select gen_random_uuid(), p."BonusOptionId", x."ItemId", 1 + floor(random() * 2)::int, 0
from data."ItemItemOfItemSet" x
join config."ItemOfItemSet" p on p."Id"=x."ItemOfItemSetId"
join bonus_set s on s.set_id=p."ItemSetGroupId"
where not exists (select from data."ItemOptionLink" l where l."ItemId"=x."ItemId" and l."ItemOptionId"=p."BonusOptionId");

select b.key, b.low, b.high, count(distinct s.set_id) as sets, count(distinct p."Id") as parts,
  (select count(*) from data."ItemOptionLink" l where l."ItemOptionId"=b.option_id) as made_by_players
from bonus b join bonus_set s on s.option_id=b.option_id join config."ItemOfItemSet" p on p."BonusOptionId"=b.option_id
group by b.key, b.low, b.high, b.option_id order by min(b.first_set);
commit;
