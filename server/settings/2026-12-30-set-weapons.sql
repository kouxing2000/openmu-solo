-- Adds a weapon of each class to the two small sets for the attack, "Assault" and "Precision" of 2026-12-30-new-sets.sql.
-- Three parts give what they gave before, so the weapon can still be an excellent one. The weapon of the set is the fourth
-- part, with a bonus of its own: skill damage +30. A part of a set can't be excellent, but its base damage is a bit higher
-- than that of an excellent one. With this bonus the weapon is about as good as an excellent one with two options for
-- damage, and weaker than one with three. See docs/新套装方案.md.
-- The weapons are the last ones which need no level 380 and have no sockets, and the merchants sell all of them.
-- The client needs the same: run tools/shops/client-items.pl after this file.
-- Can be repeated. For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The number in the client, and the place of the set on its items.
create temp table attack_set on commit drop as
select s.*, ('00000092-' || lpad(to_hex(s.number + 50), 4, '0') || '-0001-0000-000000000000')::uuid as set_id,
  ('00000083-0029-' || lpad(to_hex(s.number), 4, '0') || '-0100-000000000000')::uuid as options_id
from (values (50, 1), (51, 2)) s(number, discriminator);

create temp table set_weapon on commit drop as
select s.set_id, s.discriminator, i."Id" as item_id
from attack_set s
cross join (values
  (0, 20),   -- Knight Blade, Dark Knight
  (5, 11),   -- Staff of Kundun, Dark Wizard and Magic Gladiator
  (4, 20),   -- Arrow Viper Bow, Elf
  (5, 18),   -- Demonic Stick, Summoner
  (0, 21),   -- Dark Reign Blade, Magic Gladiator
  (2, 12),   -- Great Lord Scepter, Dark Lord
  (0, 34)    -- Piercing Blade Glove, Rage Fighter
) w(item_group, number)
left join config."ItemDefinition" i on i."Group"=w.item_group and i."Number"=w.number;
do $$ begin
  if (select count(*) from config."ItemSetGroup" g join attack_set s on s.set_id=g."Id") <> 2 then raise exception 'Run 2026-12-30-new-sets.sql first.'; end if;
  if exists (select from set_weapon where item_id is null) then raise exception 'There is a weapon which the game does not have.'; end if;
  if exists (select from set_weapon w join config."ItemOfItemSet" o on o."ItemDefinitionId"=w.item_id and o."AncientSetDiscriminator"=w.discriminator and o."ItemSetGroupId"<>w.set_id)
    then raise exception 'The place of a weapon is taken by another set.'; end if;
end $$;

-- An option needs one part more than its number says. The places go on after the ones of the first file.
create temp table weapon_option on commit drop as
select s.number as client_set, s.options_id, o.*
from attack_set s
join (values
  (50, 3, 'b8b214b1-396b-4ca8-9a77-240aa70a989b'::uuid, 30.0),   -- skill damage
  (51, 5, 'b8b214b1-396b-4ca8-9a77-240aa70a989b', 30.0)
) o(for_set, place, attribute_id, value) on o.for_set=s.number;

insert into config."PowerUpDefinitionValue" ("Id", "Value", "AggregateType")
select md5('new set value ' || o.client_set || ' ' || o.place)::uuid, o.value, 0 from weapon_option o
on conflict ("Id") do update set "Value"=excluded."Value", "AggregateType"=excluded."AggregateType";
insert into config."PowerUpDefinition" ("Id", "TargetAttributeId", "BoostId")
select md5('new set boost ' || o.client_set || ' ' || o.place)::uuid, o.attribute_id, md5('new set value ' || o.client_set || ' ' || o.place)::uuid from weapon_option o
on conflict ("Id") do update set "TargetAttributeId"=excluded."TargetAttributeId";
insert into config."IncreasableItemOption"
select (jsonb_populate_record(t, jsonb_build_object('Id', '00000088-0029-' || lpad(to_hex(o.client_set), 4, '0') || '-' || lpad(to_hex(o.place), 2, '0') || '00-000000000000',
  'ItemOptionDefinitionId', o.options_id, 'PowerUpDefinitionId', md5('new set boost ' || o.client_set || ' ' || o.place)::uuid, 'Number', 3))).*
from weapon_option o
join config."IncreasableItemOption" t on t."Id"='00000088-0029-000c-0100-000000000000'   -- an option of the set Vicious as the template
on conflict ("Id") do update set "Number"=excluded."Number";
insert into config."ItemOfItemSet" ("Id", "ItemSetGroupId", "ItemDefinitionId", "BonusOptionId", "AncientSetDiscriminator")
select md5('new set part ' || w.set_id || w.item_id)::uuid, w.set_id, w.item_id, null, w.discriminator from set_weapon w
on conflict ("Id") do nothing;
insert into config."ItemDefinitionItemSetGroup" ("ItemDefinitionId", "ItemSetGroupId")
select w.item_id, w.set_id from set_weapon w
on conflict do nothing;

select s.number as "set", split_part(g."Name", '||', 1) as name, (select count(*) from config."ItemOfItemSet" o where o."ItemSetGroupId"=s.set_id) as parts,
  (select string_agg(o."Number" + 1 || ': ' || split_part(a."Designation", '||', 1) || ' ' || v."Value"::numeric(6, 2), ', ' order by o."Number", o."Id")
   from config."IncreasableItemOption" o join config."PowerUpDefinition" p on p."Id"=o."PowerUpDefinitionId" join config."PowerUpDefinitionValue" v on v."Id"=p."BoostId"
   join config."AttributeDefinition" a on a."Id"=p."TargetAttributeId" where o."ItemOptionDefinitionId"=s.options_id) as bonuses
from attack_set s join config."ItemSetGroup" g on g."Id"=s.set_id order by 1;
commit;
