-- 1. The bots in the party of a player tell what they bought in town, with the Chinese lines of bot-chat/lines.zh-CN.txt.
-- 2. The members of the own party, guild and alliance can't be hit. For a stopped server.
\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || $chat${"PurchaseLines":{"$id":"","$values":[{"$id":"","Gesture":0,"Text":"刚买了{items}，钱包瘦了一圈","When":0},{"$id":"","Gesture":0,"Text":"{items}到手，今晚只能喝西北风了","When":0},{"$id":"","Gesture":0,"Text":"老板说{items}是最后一件，我信了","When":0},{"$id":"","Gesture":0,"Text":"买了{items}，别问强不强，问就是好看","When":0},{"$id":"","Gesture":0,"Text":"{items}，以后就是我的传家宝","When":0},{"$id":"","Gesture":0,"Text":"换上{items}，走路都带风","When":0},{"$id":"","Gesture":0,"Text":"又剁手了：{items}","When":0},{"$id":"","Gesture":0,"Text":"{items}，砍了半天价，一分没少","When":0},{"$id":"","Gesture":0,"Text":"攒了半天的钱，全换成{items}了","When":0},{"$id":"","Gesture":0,"Text":"{items}买好了，谁也别拦我，我要去打怪","When":0},{"$id":"","Gesture":0,"Text":"{items}，老板问要不要包起来，我说直接穿走","When":0},{"$id":"","Gesture":0,"Text":"买了{items}，下次组队先叫我","When":0}]}}$chat$::jsonb)::text
where "TypeId"='b3234cc4-1365-463a-b0de-603f9d7d86a2';
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"ProtectsAllies": true}'::jsonb)::text
where "TypeId"='e64b0d27-8c1f-4a95-b3d8-27f5a09c61be';
commit;
