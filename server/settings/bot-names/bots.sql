-- The list for rename.pl: the name and the class number of each bot. All other names are listed with "-", because no bot may
-- get them: those of the players, and of the AI friends, who keep their name because their memory contains it.
-- The server creates the table of the AI friends only when it needs it.
select to_regclass('teammate."TeammateProfile"') is not null as has_ai_friends \gset
create temporary table ai_friend(id uuid);
\if :has_ai_friends
insert into ai_friend select "TeammateId" from teammate."TeammateProfile";
\endif
select c."Name", case when a."IsBot" and c."Id" not in (select id from ai_friend where id is not null) then cc."Number"::text else '-' end
from data."Character" c
join data."Account" a on a."Id"=c."AccountId"
join config."CharacterClass" cc on cc."Id"=c."CharacterClassId"
order by 1;
