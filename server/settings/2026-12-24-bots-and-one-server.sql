-- The first settings of a new database: switches on the bots, their guilds and two commands of the game masters
-- (/setmasterlevel and /setmasterleveluppoints), and keeps only one of the three game servers, so that everybody meets.
-- For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"Enabled": true}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
update config."PlugInConfiguration" set "IsActive"=true
where "TypeId" in ('a3c5e1d7-6b24-4f0e-9d8a-51c7f2b36e94', '69ac0b9e-1063-448e-abd6-c5837a1e8a4b', 'e401ca16-7827-495b-9dd0-eabdff39901e');
delete from config."GameServerEndpoint" where "GameServerDefinitionId" in (select "Id" from config."GameServerDefinition" where "ServerID" in (1, 2));
delete from config."GameServerDefinition" where "ServerID" in (1, 2);
commit;
