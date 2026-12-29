-- Moss and the merchant of the ancient sets stand further away from the other merchants in Lorencia, so that nobody clicks
-- them by accident. Lahap, who splits the packed jewels, stands next to the merchant who sells the jewels; the merchant of
-- the skill books makes room for him, like in tools/shops/make-shops.pl.
-- That script also tells the game client that Lahap is in Lorencia. Can be repeated. After 2026-12-28-unknown-set-items.sql
-- this file is needed again, because that one puts its merchant back.
-- Made on 2026-12-29, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

insert into config."MonsterSpawnArea"
select (jsonb_populate_record(s, jsonb_build_object('Id', '00000602-0100-0000-0000-000000000000', 'GameMapId', g."Id",
  'X1', 132, 'X2', 132, 'Y1', 137, 'Y2', 137, 'Direction', 3))).*
from config."MonsterSpawnArea" s
join config."MonsterDefinition" m on m."Id"=s."MonsterDefinitionId" and m."Number"=256
join config."GameMapDefinition" g on g."Number"=0
where s."Id" <> '00000602-0100-0000-0000-000000000000'
limit 1
on conflict ("Id") do nothing;

update config."MonsterSpawnArea" s set "X1"=p.x, "X2"=p.x, "Y1"=p.y, "Y2"=p.y
from (values (492, 137, 145), (799, 136, 147), (821, 130, 137), (256, 132, 137)) p(number, x, y)
join config."MonsterDefinition" m on m."Number"=p.number
join config."GameMapDefinition" g on g."Number"=0
where s."MonsterDefinitionId"=m."Id" and s."GameMapId"=g."Id";

select m."Number", split_part(m."Designation", '||', 1) as name, s."X1", s."Y1", s."Direction", s."Quantity", s."SpawnTrigger"
from config."MonsterSpawnArea" s
join config."MonsterDefinition" m on m."Id"=s."MonsterDefinitionId"
join config."GameMapDefinition" g on g."Id"=s."GameMapId" and g."Number"=0
where m."Number" in (256, 492, 799, 821, 822) order by 1;
commit;
