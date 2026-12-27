-- Every bot gets an excellent pendant and two excellent rings, as soon as its level allows it. For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"ExcellentJewelry": true}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
