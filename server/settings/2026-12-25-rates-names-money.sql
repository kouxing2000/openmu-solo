-- Experience x50, jewels x100, Chinese character names, and 1,000,000 zen for new characters.
-- Made on 2026-12-25 while the server was stopped. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;
update config."GameConfiguration" set "ExperienceRate"=50, "MasterExperienceRate"=50, "CharacterNameRegex"='^([a-zA-Z0-9]{3,10}|[a-zA-Z0-9\u4e00-\u9fff]{2,10})$';
update config."DropItemGroup" set "Chance"=0.1 where "Chance"=0.001 and ("Description" like 'The jewels drop item group%' or "Description" like 'Jewel of Guardian%');
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"Money": 1000000}'::jsonb)::text
where "TypeId"='6dce0740-01d2-45ff-bffe-bde8c6ea55be';
commit;
