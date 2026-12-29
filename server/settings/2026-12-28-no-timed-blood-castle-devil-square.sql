-- Blood Castle and Devil Square don't start by the clock anymore, so that their announcements don't disturb the game.
-- They can be entered at any time: with /bc and /ds, or with a ticket at the original entrances.
-- To get the timetable back, activate BloodCastleStartPlugIn and DevilSquareStartPlugIn on the plugins page of the admin panel.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration" set "IsActive"=false
where "TypeId" in ('95e68c14-ad87-4b3c-af46-45b8f1c3bc2a', '61c61a58-211e-4d6a-9ea1-d25e0c4a47c5');
commit;
