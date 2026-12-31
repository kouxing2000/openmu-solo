-- Dark Lords among the bots who were created before BotSkillPlanner.cs spent nearly nothing for energy, so they never
-- learned a skill besides their first one. Those who don't level up get no new points for it. This moves the points which
-- they need from vitality to energy: 79 for Fire Burst, 102 for the critical damage of the party (with 300 leadership),
-- 150 for Fire Scream and all the others. They buy the scrolls themselves. The characters of players stay as they are.
-- Can be repeated. A new installation has no such bots, so nothing happens there.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

create temporary table dark_lords on commit drop as
select bot."Name", energy."Id" as energy_id, vitality."Id" as vitality_id,
       case when level."Value" >= 140 then 150
            when level."Value" >= 100 and leadership."Value" >= 300 then 102
            when level."Value" >= 60 then 79
            else 0 end - energy."Value" as missing,
       vitality."Value" as vitality
from data."Character" bot
join data."Account" account on account."Id"=bot."AccountId" and account."IsBot"
join config."CharacterClass" class on class."Id"=bot."CharacterClassId" and class."Number" in (16, 17)
cross join lateral (select stat."Id", stat."Value" from data."StatAttribute" stat join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                    where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Level(\||$)') level
cross join lateral (select stat."Id", stat."Value" from data."StatAttribute" stat join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                    where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Base Energy(\||$)') energy
cross join lateral (select stat."Id", stat."Value" from data."StatAttribute" stat join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                    where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Base Vitality(\||$)') vitality
cross join lateral (select stat."Id", stat."Value" from data."StatAttribute" stat join config."AttributeDefinition" attribute on attribute."Id"=stat."DefinitionId"
                    where stat."CharacterId"=bot."Id" and attribute."Designation" ~ '^Base Leadership(\||$)') leadership;

-- Some vitality stays.
delete from dark_lords where missing <= 0 or vitality - missing < 60;

update data."StatAttribute" stat set "Value"=stat."Value"+lord.missing from dark_lords lord where stat."Id"=lord.energy_id;
update data."StatAttribute" stat set "Value"=stat."Value"-lord.missing from dark_lords lord where stat."Id"=lord.vitality_id;
select count(*) as changed_bots from dark_lords;

commit;
