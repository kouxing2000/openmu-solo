-- The items for make-shops.pl: psql -At -F '|' -f items.sql -o items.txt
-- The last two columns are the ids of the luck option and of the additional option; of several ones damage is preferred.
select i."Id", i."Group", i."Number", coalesce((regexp_match(i."Name",'zh-CN=([^|]*)'))[1], split_part(i."Name",'||',1)), i."Width", i."Height", i."DropLevel",
  coalesce((select max(r."MinimumValue") from config."AttributeRequirement" r join config."AttributeDefinition" a on a."Id"=r."AttributeId" where r."ItemDefinitionId"=i."Id" and split_part(a."Designation",'||',1)='Level'),0),
  (select string_agg(c."Number"::text, ',' order by c."Number") from config."ItemDefinitionCharacterClass" x join config."CharacterClass" c on c."Id"=x."CharacterClassId" where x."ItemDefinitionId"=i."Id"),
  i."IsAmmunition", i."MaximumSockets", i."SkillId" is not null, i."Durability", i."MaximumItemLevel",
  (select o."Id" from config."ItemDefinitionItemOptionDefinition" x join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=x."ItemOptionDefinitionId" where x."ItemDefinitionId"=i."Id" and o."OptionTypeId"='3e3e9be8-4e16-4f27-a7cf-986d48454d76' limit 1),
  (select o."Id" from config."ItemDefinitionItemOptionDefinition" x join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=x."ItemOptionDefinitionId"
    join config."ItemOptionOfLevel" l on l."IncreasableItemOptionId"=o."Id" and l."Level"=3 left join config."PowerUpDefinition" p on p."Id"=l."PowerUpDefinitionId" left join config."AttributeDefinition" a on a."Id"=p."TargetAttributeId"
    where x."ItemDefinitionId"=i."Id" and o."OptionTypeId"='f193f91e-86d7-4456-add8-a3667e731303'
    order by case when a."Designation" like 'Physical%' then 0 when a."Designation" like 'Wizardry%' then 1 when a."Designation" like 'Curse%' then 2 else 3 end, o."Number" limit 1)
from config."ItemDefinition" i
where i."IsActive"
order by i."Group", i."Number";
