-- The unknown set armor of the merchant "Ancient sets" (number 799) gives the better gear more often: the chance of a piece
-- is proportional to its level. Before, each set had the same chance, so that knights got leather pants (level 8) twice as
-- often as dragon pants (level 55). When a piece belongs to two sets, both have the same chance.
-- The unknown rings and pendants stay as they are: there, a low level doesn't mean a worse item.
-- After 2026-12-28-unknown-set-items.sql, which writes the old chances: run this one again if you run that one again.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;

-- The values stay in their order: "$id" has to be the first property of each object, so this is json and not jsonb.
update config."PlugInConfiguration" p
set "CustomConfiguration"=(
  select json_object_agg(e.key, case when e.key='RewardGroups' then json_build_object('$id', '', '$values', (
      select json_agg(case when (g.reward_group->>'MossItemNumber')::int between 235 and 269 then json_build_object('$id', '',
          'MossItemGroup', g.reward_group->'MossItemGroup', 'MossItemNumber', g.reward_group->'MossItemNumber', 'Price', g.reward_group->'Price',
          'Rewards', json_build_object('$id', '', '$values', (
            select json_agg(json_build_object('$id', '', 'ItemGroup', r.reward->'ItemGroup', 'ItemNumber', r.reward->'ItemNumber', 'Announce', r.reward->'Announce',
              'Weight', i."DropLevel", 'AncientChancePercentage', r.reward->'AncientChancePercentage') order by r.place)
            from json_array_elements(g.reward_group->'Rewards'->'$values') with ordinality r(reward, place)
            join config."ItemDefinition" i on i."Group"=(r.reward->>'ItemGroup')::int and i."Number"=(r.reward->>'ItemNumber')::int)))
        else g.reward_group end order by g.place)
      from json_array_elements(e.value->'$values') with ordinality g(reward_group, place)))
    else e.value end order by e.place)
  from json_each(p."CustomConfiguration"::json) with ordinality e(key, value, place))::text
where p."TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb';

create temp table chances on commit drop as
select (g->>'MossItemNumber')::int as good, i."Name" as item, (r->>'Weight')::int as weight, i."DropLevel" as level
from config."PlugInConfiguration" p
cross join json_array_elements(p."CustomConfiguration"::json->'RewardGroups'->'$values') g
cross join json_array_elements(g->'Rewards'->'$values') r
join config."ItemDefinition" i on i."Group"=(r->>'ItemGroup')::int and i."Number"=(r->>'ItemNumber')::int
where p."TypeId"='477c42de-c6bd-4435-bdd1-e39be267f7cb' and (g->>'MossItemNumber')::int between 235 and 269;

do $$ begin
  if (select count(distinct good) from chances where weight=level and weight>0) <> 33 or exists (select from chances where weight<>level) then
    raise exception 'Not all of the 33 unknown set items got their chances.';
  end if;
end $$;

commit;
