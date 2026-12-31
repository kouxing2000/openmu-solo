-- Which files of server/settings a save has that was made before saves remembered it (the table solo.applied, see
-- server-common.ps1). One row for each version which was published until then: a trace which its files left in the save,
-- and the files which were new. update.ps1 reads it. It never needs another row, because saves remember their files now.
select file, is_there from (values
  -- 2026-12-27
  (exists(select from config."PlugInConfiguration" where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63' and "CustomConfiguration" like '%"PopulationOnDemand"%'), array[
    '2026-12-24-bots-and-one-server.sql',
    '2026-12-25-guaranteed-success.sql',
    '2026-12-25-more-bots.sql',
    '2026-12-25-rates-names-money.sql',
    '2026-12-26-bot-chat-party-only.sql',
    '2026-12-26-bot-chat.sql',
    '2026-12-26-drops-money-companions.sql',
    '2026-12-26-excellent-jewelry.sql',
    '2026-12-26-new-companions.sql',
    '2026-12-26-purchases-and-allies.sql',
    '2026-12-26-regular-teams.sql',
    '2026-12-27-bot-names.sql',
    '2026-12-27-chinese-messages.sql',
    '2026-12-27-drops-excellent-no-tickets.sql',
    '2026-12-27-high-level-experience.sql',
    '2026-12-27-jewel-prices.sql',
    '2026-12-27-population-on-demand.sql',
    '2026-12-27-quest-items-only-in-the-shop.sql',
    '2026-12-27-upgrades.sql']),
  -- 2026-12-28
  (exists(select from config."ItemDefinition" where "Group"=14 and "Number"=200), array[
    '2026-12-28-cheaper-jewels.sql',
    '2026-12-28-no-timed-blood-castle-devil-square.sql',
    '2026-12-28-no-timed-chaos-castle.sql',
    '2026-12-28-only-excellent-gear-drops.sql',
    '2026-12-28-unknown-excellent-items.sql',
    '2026-12-28-unknown-set-items.sql']),
  -- 2026-12-29, in the morning
  (exists(select from config."ItemDefinition" where "Group"=13 and "Number"=270), array[
    '2026-12-29-merchants-further-apart.sql',
    '2026-12-29-sell-worn-shop-goods.sql',
    '2026-12-29-unknown-set-jewelry.sql']),
  -- 2026-12-30, 11:42
  (exists(select from config."ItemLevelBonusTable" where "Id"='b1d6f3a2-7c41-4e0b-9a58-2e6c8d4f7a02'), array[
    '2026-12-29-cheaper-wings.sql',
    '2026-12-29-fairer-shop-prices.sql',
    '2026-12-29-panda-and-sphere-prices.sql',
    '2026-12-30-effects-like-the-descriptions.sql',
    '2026-12-30-seal-prices.sql',
    '2026-12-30-weaker-cape-of-lord.sql']),
  -- 2026-12-30, 13:28
  (exists(select from config."ItemStatProfile" where "Name"='secondTierWing' and "LevelPerItemLevel"=5), array[
    '2026-12-30-better-unknown-set-armor.sql',
    '2026-12-30-required-level-of-upgrades.sql',
    '2026-12-30-simple-pets-for-bots.sql']),
  -- 2026-12-30, 19:49
  (exists(select from config."ItemOptionDefinition" where "Id"=md5('single part bonus definition double damage')::uuid), array[
    '2026-12-30-inherited-sets.sql',
    '2026-12-30-new-sets.sql',
    '2026-12-30-set-armor.sql',
    '2026-12-30-set-weapons.sql',
    '2026-12-30-single-part-bonus.sql']),
  -- 2026-12-31
  (exists(select from config."PlugInConfiguration" where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63' and "CustomConfiguration" like '%"FemaleCharacterNames"%'), array[
    '2026-12-30-energy-for-dark-lords.sql',
    '2026-12-31-bot-names-by-gender.sql',
    '2026-12-31-pure-energy-elves.sql'])
) version(is_there, files) cross join unnest(files) file order by file;
