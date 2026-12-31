-- Prepares the copy of the save for fight.js. Never run it on the save itself: run.sh is the only one which should use it.
\set ON_ERROR_STOP on
begin;

-- The second server uses other ports, and no bots.
update config."GameServerEndpoint" set "NetworkPort" = "NetworkPort" + 1000;
update config."ConnectServerDefinition" set "ClientListenerPort" = "ClientListenerPort" + 1000;
update config."ChatServerEndpoint" set "NetworkPort" = "NetworkPort" + 1000;
update config."PlugInConfiguration" set "IsActive" = false where "TypeId" = '6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';

-- The spider becomes a dummy: it stands still, does nothing, and lives forever. Its defense is 400.
update config."MonsterDefinition" set "MoveRange" = 0, "ViewRange" = 0, "AttackRange" = 0 where "Number" = 3;
update config."MonsterAttribute" v set "Value" = n.value
from config."AttributeDefinition" a, config."MonsterDefinition" m,
  (values ('Maximum Health', 2000000000), ('Base Defense', 400), ('Defense Rate (PvM)', 0), ('Attack Rate (PvM)', 0), ('Minimum Physical Base Damage', 0), ('Maximum Physical Base Damage', 0)) n(name, value)
where a."Id" = v."AttributeDefinitionId" and m."Id" = v."MonsterDefinitionId" and m."Number" = 3 and split_part(a."Designation", '||', 1) = n.name;

-- Three of them stand on free fields of Lorencia, too far from each other to be hit by the same skill, and a group of characters beside each.
create temp table spider as select s.* from config."MonsterSpawnArea" s join config."MonsterDefinition" m on m."Id" = s."MonsterDefinitionId" join config."GameMapDefinition" g on g."Id" = s."GameMapId"
where m."Number" = 3 and g."Number" = 0 limit 1;
delete from config."MonsterSpawnArea" s using spider t where s."GameMapId" = t."GameMapId" and s."MonsterDefinitionId" = t."MonsterDefinitionId";
insert into config."MonsterSpawnArea" select (jsonb_populate_record(t, jsonb_build_object('Id', gen_random_uuid(), 'X1', x, 'X2', x, 'Y1', 109, 'Y2', 109, 'Quantity', 1))).*
from spider t, unnest(array[191, 207, 223]) x;
update data."Character" c set "PositionX" = p.x, "PositionY" = 109, "CurrentMapId" = (select "GameMapId" from spider)
from (values ('testgmDk', 190), ('testgmDw', 190), ('testgmElf', 190), ('testgmDl', 190), ('testgmMg', 190), ('testgm2Sum', 206), ('testgm2Rf', 206), ('test400Mg', 222), ('quest3Dk', 222)) p(who, x)
where c."Name" = p.who;

-- These two hit each other for a long time.
update data."StatAttribute" s set "Value" = 60000 from data."Character" c, config."AttributeDefinition" a
where s."CharacterId" = c."Id" and a."Id" = s."DefinitionId" and c."Name" in ('quest3Dk', 'test400Mg') and split_part(a."Designation", '||', 1) = 'Base Vitality';

-- Whoever wears the guardian angel has only critical hits. Their damage doesn't vary, so two of them can be compared exactly.
insert into config."ItemBasePowerUpDefinition" ("Id", "ItemDefinitionId", "TargetAttributeId", "BaseValue", "AggregateType")
select gen_random_uuid(), i."Id", a."Id", 1, 0 from config."ItemDefinition" i, config."AttributeDefinition" a
where i."Group" = 13 and i."Number" = 0 and split_part(a."Designation", '||', 1) = 'Critical Damage Chance';

create schema fight;

-- What a set gives by its options, and what each of its parts gives. "number" 1 comes with the second part, and so on.
create view fight.bonus as
select s."Id" as set_id, o."Number" as number, 0 as level, split_part(a."Designation", '||', 1) as attribute, v."Value" as value
from config."ItemSetGroup" s
join config."IncreasableItemOption" o on o."ItemOptionDefinitionId" = s."OptionsId"
join config."PowerUpDefinition" p on p."Id" = o."PowerUpDefinitionId"
join config."AttributeDefinition" a on a."Id" = p."TargetAttributeId"
join config."PowerUpDefinitionValue" v on v."Id" = p."BoostId"
union
select i."ItemSetGroupId", 0, l."Level", split_part(a."Designation", '||', 1), v."Value"
from config."ItemOfItemSet" i
join config."ItemOptionOfLevel" l on l."IncreasableItemOptionId" = i."BonusOptionId"
join config."PowerUpDefinition" p on p."Id" = l."PowerUpDefinitionId"
join config."AttributeDefinition" a on a."Id" = p."TargetAttributeId"
join config."PowerUpDefinitionValue" v on v."Id" = p."BoostId";

create function fight.set_id(number int) returns uuid language sql immutable as $$
  select ('00000092-' || lpad(to_hex(number + 50), 4, '0') || '-0001-0000-000000000000')::uuid $$;

-- Dresses a character: g and n are the item, set the number of its set in the client, b the level of its own bonus.
create function fight.dress(who text, parts jsonb) returns void language plpgsql as $$
declare inventory uuid; part jsonb; item uuid; definition uuid; member uuid; bonus uuid;
begin
  select "InventoryId" into strict inventory from data."Character" where "Name" = who;
  -- The weapons stay unless there is another one. Wings go, because they take a bit of health for each hit.
  update data."Item" set "ItemStorageId" = null where "ItemStorageId" = inventory
    and ("ItemSlot" between 2 and 11 or "ItemSlot" in (select (p ->> 'slot')::int from jsonb_array_elements(parts) p));
  update data."Item" set "Durability" = 255 where "ItemStorageId" = inventory and "ItemSlot" < 2;
  update data."StatAttribute" s set "Value" = 100000 from data."Character" c, config."AttributeDefinition" a
  where c."Name" = who and s."CharacterId" = c."Id" and a."Id" = s."DefinitionId" and split_part(a."Designation", '||', 1) in ('Current Health', 'Current Mana', 'Current Ability', 'Current Shield');
  for part in select * from jsonb_array_elements(parts) loop
    item := gen_random_uuid();
    select "Id" into strict definition from config."ItemDefinition" where "Group" = (part ->> 'g')::int and "Number" = (part ->> 'n')::int;
    insert into data."Item" ("Id", "ItemStorageId", "DefinitionId", "ItemSlot", "Durability", "Level", "HasSkill", "SocketCount", "PetExperience")
    values (item, inventory, definition, (part ->> 'slot')::int, 255, 0, false, 0, 0);
    if part ? 'set' then
      select "Id", "BonusOptionId" into strict member, bonus from config."ItemOfItemSet" where "ItemDefinitionId" = definition and "ItemSetGroupId" = fight.set_id((part ->> 'set')::int);
      insert into data."ItemItemOfItemSet" ("ItemId", "ItemOfItemSetId") values (item, member);
      insert into data."ItemOptionLink" ("Id", "ItemOptionId", "ItemId", "Level", "Index") values (gen_random_uuid(), bonus, item, (part ->> 'b')::int, 0);
    end if;
  end loop;
end $$;
commit;
