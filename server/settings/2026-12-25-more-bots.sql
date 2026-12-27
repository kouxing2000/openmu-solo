-- 140 instead of 100 bots, so that enough of them are online at any time of the day for a castle siege with /siege:
-- 28 accounts with 5 characters each. Run it while the server is stopped; the missing accounts are created at its next start.
\set ON_ERROR_STOP on
update config."PlugInConfiguration"
set "CustomConfiguration" = regexp_replace("CustomConfiguration", '"NumberOfAccounts": \d+', '"NumberOfAccounts": 28')
where "TypeId" = '6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
