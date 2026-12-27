-- Only the bots in the party of a player have conversations, in the party chat. For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"ConversationsInPartyOnly": true}'::jsonb)::text
where "TypeId"='b3234cc4-1365-463a-b0de-603f9d7d86a2';
commit;
