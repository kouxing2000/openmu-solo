-- Each character gets a regular team: the bots of its first /team come first at the next calls, too, and only grow together with it.
-- They are in the friend list of the character. For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"RegularTeams": true}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
