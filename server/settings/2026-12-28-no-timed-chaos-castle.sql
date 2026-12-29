-- The Chaos Castle doesn't open every four hours anymore, and isn't announced. A player starts it at any time with /cc.
-- A game master can't start it with /startcc while it's off, because that command needs the timetable too.
-- To get the timetable back: set "IsActive" to true, in the admin panel at the plugins or here.
-- Made on 2026-12-28, for a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;
do $$ declare changed int; begin
  update config."PlugInConfiguration" set "IsActive"=false where "TypeId"='3ad96a70-ed24-4979-80b8-169e461e548f';
  get diagnostics changed = row_count;
  if changed <> 1 then
    raise exception 'The timetable of the Chaos Castle was not found.';
  end if;
end $$;
commit;
