-- A new batch of 30 companion accounts with the personal builds and outfits. Each has one character per stage: levels 1-50, 51-100, 101-200, 201-300 and 301-400.
-- The missing ones are created at the next start of the server. The existing accounts stay as they are.
-- In the open world, as many opponents fight as the party of the player has members. For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"CompanionMaximumLevel": 400, "CompanionsPerStage": 30, "EqualFights": true}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
