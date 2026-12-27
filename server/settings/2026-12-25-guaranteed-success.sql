-- Activates the feature plugin "Guaranteed success": every jewel, crafting and fruit succeeds.
\set ON_ERROR_STOP on
insert into config."PlugInConfiguration" ("Id","GameConfigurationId","TypeId","IsActive") values ('5b0f0b57-6c0b-4c55-9f0c-2c1d3b7e8a41','00000001-0001-0000-0000-000000000000','5b0f0b57-6c0b-4c55-9f0c-2c1d3b7e8a41',true) on conflict ("Id") do update set "IsActive"=true;
