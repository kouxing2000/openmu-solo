-- The bots are only in the game around the players: about 30 on the map of each player, and more when somebody needs them for a team,
-- a guild war, a soccer match or a castle siege. Only the masters of the bot guilds always stay. This takes load off the server.
-- For a stopped server. The settings are changed as text, so that their order stays as it is.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=regexp_replace(
    regexp_replace("CustomConfiguration", ',\s*"(PopulationOnDemand|BotsPerPlayerMap|BotsPerGathering)"\s*:\s*[^,}\s]+', '', 'g'),
    '\s*\}\s*$',
    ', "PopulationOnDemand": true, "BotsPerPlayerMap": 30, "BotsPerGathering": 100}')
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
