-- Each + of wings, capes, rings and pendants raises the level which they require, like the client writes it in their
-- descriptions: by 4, and by 5 for the second wings. The third wings always need 400.
-- The client doesn't let a player wear them any sooner, but bots have no client, so theirs were upgraded too far.
-- What somebody already wears stays on. Can be repeated.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

update config."ItemStatProfile" set "LevelPerItemLevel" = 4 where "Name" in ('firstTierWing', 'secondTierCape', 'helper');
update config."ItemStatProfile" set "LevelPerItemLevel" = 5 where "Name" = 'secondTierWing';

do $$ begin
  if (select count(*) from config."ItemStatProfile" where "LevelPerItemLevel" in (4, 5)) <> 4 then
    raise exception 'Not all four profiles were found.';
  end if;
end $$;

commit;
