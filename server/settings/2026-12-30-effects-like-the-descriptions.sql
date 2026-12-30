-- Gives items the effect which the client describes. Where both differed, some of the effects were far too strong, e.g. every hit
-- was an excellent one with the Kantata set. Items whose description would hurt the balance are not in here.
--                                                              described        before
--   Kantata set, complete: chance of an excellent hit             +10 %         every hit
--   Harmony: SD decrease rate of weapons, staffs               3 .. 13 %        all of the SD is skipped
--   Berserker set: skill damage                                     +40         +50
--   Lightning seed: critical damage                         30/32/35/40/50      15/20/25/30/40
--   Earth seed: 30 .. 38 of                                    vitality         health
--   Excellent armor and rings: money of monsters                  +30 %         +40 %
--   Boots with the option of level 380: SD                         +700         +200
--   Second wings and capes: defense for each level         2/4/6 .. 57          3/6/9 .. 66
--   Cape of Overrule: absorbed damage                              24 %         39 %, but 24 % for the Cape of Emperor
--   excellent Chaos Dragon Axe, Nature Bow, Lightning Staff   +15/+30/+25       +39/+34/+20, the staff more magic power
--   Lilium set: defense of all parts                                186         268, more than the older Aura set has
--   Lilium gloves: attack speed                                    0         +6
--   Lilium set: strength and agility                             62, 20         75 .. 150, 20 .. 50. The client let it be worn, the server didn't
--   Panda Transformation Ring: damage                               +30         +60
--   Pet Panda and Pet Unicorn: defense                              +50         +100
--   Potion of Bless                              60 s, gates and statues        120 s, everything
--   Gladiator's Honor, Jack O'Lantern Blessings             60 min, 30 min      30 min, 32 min
-- The Potion of Bless needs the changed server. Can be repeated.
-- .claude/skills/test-in-game/scripts/effects/compare.sh compares all items with the files of the client.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary view attribute as select "Id" id, "Designation" name from config."AttributeDefinition";

-- All options of items with their value. A name in the database is followed by its translations.
create temporary view option_value as
select split_part(d."Name", '||', 1) definition, o."Number" number, l."Level" level, p."Id" power_up, v."Id" value, v."Value" amount, a.name attribute
from config."ItemOptionDefinition" d
join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=d."Id"
left join config."ItemOptionOfLevel" l on l."IncreasableItemOptionId"=o."Id"
join config."PowerUpDefinition" p on p."Id"=coalesce(l."PowerUpDefinitionId", o."PowerUpDefinitionId")
join config."PowerUpDefinitionValue" v on v."Id"=p."BoostId"
join attribute a on a.id=p."TargetAttributeId";

create temporary table wanted (definition text, attribute text, level integer, amount real) on commit drop;
insert into wanted values
  ('Kantata (Ancient Set)', 'Excellent Damage Chance', null, 0.1),
  ('Berserker (Ancient Set)', 'Skill Damage Bonus', null, 40),
  ('Excellent Defense Options', 'Money Drop Amount Rate', null, 1.3),
  ('Guardian Option (Boots)', 'Maximum Shield', null, 700),
  ('Socket Options (Lightning)', 'Critical Damage Bonus', 1, 30), ('Socket Options (Lightning)', 'Critical Damage Bonus', 2, 32),
  ('Socket Options (Lightning)', 'Critical Damage Bonus', 3, 35), ('Socket Options (Lightning)', 'Critical Damage Bonus', 4, 40),
  ('Socket Options (Lightning)', 'Critical Damage Bonus', 5, 50);
update config."PowerUpDefinitionValue" v set "Value"=w.amount
from wanted w join option_value o on o.definition=w.definition and o.attribute=w.attribute and o.level is not distinct from w.level
where v."Id"=o.value;

-- The server takes the value off the part of the damage which the SD receives, 0.9, so it has to be 0.03 for 3 %.
update config."PowerUpDefinitionValue" v set "Value"=o.amount / 100
from option_value o where v."Id"=o.value and o.attribute='SD decrease rate increase' and o.amount >= 1;

update config."PowerUpDefinition" p set "TargetAttributeId"=(select id from attribute where name='Total Vitality')
from option_value o where p."Id"=o.power_up and o.definition='Socket Options (Earth)' and o.attribute='Maximum Health';

-- The second wings and capes get a table of their own, the first wings keep the old one.
insert into config."ItemLevelBonusTable" ("Id", "GameConfigurationId", "Name", "Description")
select 'b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a01', "Id", 'Defense Bonus (2nd Wings and Capes)||zh-CN=二代翅膀和披风防御加成', 'The defense bonus per item level of second wings and capes.'
from config."GameConfiguration" on conflict ("Id") do nothing;
delete from config."LevelBonus" where "ItemLevelBonusTableId"='b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a01';
insert into config."LevelBonus" ("Id", "ItemLevelBonusTableId", "Level", "AdditionalValue")
select gen_random_uuid(), 'b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a01', level, amount
from unnest(array[2, 4, 6, 8, 10, 12, 14, 16, 18, 22, 27, 33, 40, 48, 57]) with ordinality t(amount, level);
update config."ItemBasePowerUpDefinition" b set "BonusPerLevelTableId"='b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a01'
from config."ItemDefinition" i
where b."ItemDefinitionId"=i."Id" and b."TargetAttributeId"=(select id from attribute where name='Base Defense')
  and (i."Group"=12 and i."Number" in (3, 4, 5, 6, 42, 49) or i."Group"=13 and i."Number"=30);

-- What an item gives on its own.
create temporary table base_value (item_group integer, item_number integer, attribute text, amount real) on commit drop;
insert into base_value values
  (12, 50, 'Damage Receive Multiplier', 0.76),
  (10, 44, 'Attack Speed Any', 0),
  (7, 44, 'Base Defense', 35), (8, 44, 'Base Defense', 49), (9, 44, 'Base Defense', 41), (10, 44, 'Base Defense', 29), (11, 44, 'Base Defense', 32),
  (13, 76, 'Late Damage Bonus (any type)', 0),
  -- The final defense is half of the described one, as for the Scroll of Defense.
  (13, 80, 'Final Defense', 25), (13, 106, 'Final Defense', 25);
update config."ItemBasePowerUpDefinition" b set "BaseValue"=w.amount
from base_value w
join config."ItemDefinition" i on i."Group"=w.item_group and i."Number"=w.item_number
join attribute a on a.name=w.attribute
where b."ItemDefinitionId"=i."Id" and b."TargetAttributeId"=a.id;

update config."ItemDefinition" i set "ExcellentBonus"=w.bonus
from (values (2, 6, 15), (4, 6, 30), (5, 7, 25)) w(item_group, item_number, bonus)
where i."Group"=w.item_group and i."Number"=w.item_number;

update config."AttributeRequirement" r set "MinimumValue"=case a.name when 'Total Strength Requirement Value' then 62 else 20 end
from config."ItemDefinition" i, attribute a
where r."ItemDefinitionId"=i."Id" and i."Number"=44 and i."Group" between 7 and 11
  and a.id=r."AttributeId" and a.name in ('Total Strength Requirement Value', 'Total Agility Requirement Value');

-- A new attribute: with it, the potion strengthens the attacks on gates and statues only.
insert into config."AttributeDefinition" ("Id", "GameConfigurationId", "Designation", "Description")
select '83f6c7f5-ad7e-403f-ab1e-e757d08adb45', "Id", 'Gate And Statue Damage Bonus',
  'The bonus which is added to the damage multiplier of 1.0 when castle gates and statues are attacked, e.g. 0.2 for 20 % more damage. It''s set by the Potion of Bless.'
from config."GameConfiguration" on conflict ("Id") do nothing;
update config."PowerUpDefinition" p set "TargetAttributeId"='83f6c7f5-ad7e-403f-ab1e-e757d08adb45'
from config."MagicEffectDefinition" m where p."MagicEffectDefinitionId"=m."Id" and m."Number"=10;

update config."PowerUpDefinitionValue" v set "Value"=0.2, "AggregateType"=0 -- 0 adds the amount
from config."MagicEffectDefinition" m join config."PowerUpDefinition" p on p."MagicEffectDefinitionId"=m."Id"
where v."Id"=p."BoostId" and m."Number"=10;

-- How long effects last, in seconds.
update config."PowerUpDefinitionValue" v set "Value"=w.seconds
from (values (10, 60), (35, 1800), (103, 3600)) w(number, seconds) join config."MagicEffectDefinition" m on m."Number"=w.number
where v."Id"=m."DurationId";

commit;
