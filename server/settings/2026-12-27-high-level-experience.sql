-- The original game adds a steeply growing extra to the experience of the levels above 255, which is more than 80 % of all the
-- experience up to level 400. It is removed: each kill gives as much more experience as needed. The levels up to 255 stay as they are.
-- ExtraExperiencePercent: 100 is the original game, 0 removes the extra. It can be changed in the admin panel, too.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
begin;
insert into config."PlugInConfiguration" ("Id", "GameConfigurationId", "TypeId", "IsActive")
select '4e67e31e-8ca7-4376-8f3e-d113f09e6fac', "Id", '4e67e31e-8ca7-4376-8f3e-d113f09e6fac', true from config."GameConfiguration"
where not exists (select from config."PlugInConfiguration" where "TypeId"='4e67e31e-8ca7-4376-8f3e-d113f09e6fac');

-- "$id" has to be the first property.
update config."PlugInConfiguration"
set "IsActive"=true, "CustomConfiguration"='{"$id": "", "ExtraExperiencePercent": 0}'
where "TypeId"='4e67e31e-8ca7-4376-8f3e-d113f09e6fac';
commit;
