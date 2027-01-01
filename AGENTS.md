# 给编程助手的说明

单机版《奇迹 MU》第六季：开源服务端 OpenMU（C#、.NET 10、PostgreSQL）加开源客户端 MuMain（C++），
再加几百个由服务端控制的电脑玩家。目标是一个人也能练级、组队、打盟战和攻城战。

这个仓库只放我们改过的东西。原版代码从官方仓库下载，游戏素材不在这里，也不能放进来，只有 README 用的几张截图例外。
这份文件只写改了什么、怎么重现；细节在它指向的文件里。

## 改动在哪里

| 位置 | 内容 |
|---|---|
| `patches/openmu/1-bots.patch` | 电脑玩家：组队跟随、固定班底、买装备、学技能、弓箭手召唤怪物、加点、战盟、足球、攻城、聊天、取名，接大模型的 AI 队友 |
| `patches/openmu/2-commands.patch` | 新的聊天命令，查看装备用的网络包，只监听一个地址的 `LISTEN_IP` |
| `patches/openmu/3-castle-siege.patch` | 随时开攻城战，复活点和双方人数平衡 |
| `patches/openmu/4-texts.patch` | 服务端提示：主要是英文和简体中文，玩家提示还有西班牙文和葡萄牙文 |
| `patches/openmu/5-game-rules.patch` | 必定成功、直接转职、卓越宝石、套装宝石和刷新卓越属性、收购价、PvP 开关、不误伤自己人、初始金币、随时进活动（赤色要塞和幻影寺院里队伍不拆），和几处原版错误的修复 |
| `patches/openmu/6-tests-and-docs.patch` | 上面这些的测试和说明 |
| `patches/mumain/client-source.patch` | 客户端：查看装备的窗口、敌方名字变红、盟战的比分、中文角色名、聊天栏图标、宝石上限、说明里写着能做成哪几套套装、中文断行 |
| `server/settings/*.sql` | 数据库设置：倍率、掉落、电脑玩家数量、台词和名字。每个文件开头写了用途 |
| `friends.ps1` | 让别的电脑能加入游戏，或者关掉。默认关着，`start-server.cmd` 用 `LISTEN_IP` 只监听本机。`invite` 用 `docs/邀请模板.md` 写一份给朋友的 AI 助手的邀请 |
| `setup-client.ps1`、`tools/setup-common.ps1` | 只装客户端，邀请里用的就是它；和 `setup.ps1` 共用下载、校验和扫描 |
| `update.ps1`、`tools/server-common.ps1` | 把已经装好的游戏换成这里的版本，存档保留；和 `setup.ps1` 共用编译、写设置和商店 |
| `start-brain.cmd`、`tools/brain` | AI 队友的示例大脑：游戏通过 MCP 找它，它再去问玩家自己的大模型 |
| `tools/shops` | 生成勇者大陆的 30 个商人和他们的货，改客户端的物品数据（摩斯、“远古套装”和拆宝石的塞尔维斯在设置里） |
| `tools/zh-client` | 客户端汉化的词表和编译脚本 |
| `.claude/skills` | 三份照着做的步骤：`before-commit` 提交前的检查，`test-in-game` 进游戏实测（里面还有用脚本开客户端、带队实战和比价格的办法），`invite-friend` 邀请朋友联机。Claude Code 会自己用，别的助手直接读里面的 `SKILL.md` |

两个 `base.txt` 是补丁对应的原版提交，补丁只保证能打在这个版本上。

## 重现

**一键安装：** 在 Windows 10 或 11 上运行 `setup.ps1`，步骤和要求见 [安装说明](docs/安装说明.md)。

**更新已经装好的：** 运行 `update.ps1`，见安装说明的「更新」。存档的 `solo.applied` 表记着执行过哪些设置，它只补缺的；更早的存档没有这张表，由 `tools/old-saves.sql` 认出来。

**只要服务端代码：** 在仓库根目录用 Git Bash 执行。

```bash
git init OpenMU && cd OpenMU
git config core.longpaths true
git fetch --depth 1 https://github.com/MUnique/OpenMU.git $(cat ../patches/openmu/base.txt)
git checkout -B main FETCH_HEAD
git apply --index --whitespace=nowarn ../patches/openmu/*.patch
dotnet build src/Startup/MUnique.OpenMU.Startup.csproj -c Release -p:ci=true
```

**数据库设置，顺序不能换：**

1. 启动一次服务端，它会建好数据库 `openmu`，然后停掉。
2. 按文件名顺序执行 `server/settings/*.sql`。后面的文件会覆盖前面的，比如掉落改过好几次。
3. 运行 `tools/shops/items.sql` 和 `make-shops.pl`，再执行生成的 SQL。它同时改客户端的 `Data/Monsters/Monsters.json`。
   再运行 `tools/shops/client-items.pl`，它改客户端的 `Data/Items`。
4. 运行 `tools/zh-client/server-texts.pl`，把公告换成中文。

**客户端：** 官方发布版就能玩，但没有查看装备的窗口和红名，盟战的比分只是角落里的一小块，不能起中文角色名，灵魂宝石只能砸到 +9，卓越宝石、套装宝石和“刷新卓越属性”用不了，商店里不显示“？？？”，看不到普通装备能做成哪几套套装，新套装的单件属性显示成“体力 +5”这种，问号防具画得不对，整组宝石、翅膀、几样药水和材料，还有收购价显示成原版的数字，印章和卷轴这些不能卖回的东西看不到买价。要这些就用 `tools/zh-client/build-client.cmd` 重新编译，再用 `install-client.ps1` 装进游戏：补丁还改了 `Data/Interface` 里的界面文件，光换 `Main.exe` 不够。

**检查：** 打完补丁后 `git diff --cached --stat` 应该是 424 个文件。

```bash
dotnet build tests/MUnique.OpenMU.Tests -p:ci=true
dotnet test tests/MUnique.OpenMU.Tests --no-build --filter "FullyQualifiedName~Bot"
```

## 新增的命令

普通角色都能用。完整写法、限制和例子见 [命令手册](命令手册.html)。

| 命令 | 作用 |
|---|---|
| `/team [1-4]`、`/team off` | 召来电脑队友，第一次召来的成为这个角色的固定班底，以后进游戏自动归队 |
| `/team status` | 列出队员的职业、等级和加点 |
| `/team swap 名字 [职业]` | 换掉一位队友，可以指定新来的是什么职业，也能写“纯智力精灵” |
| `/adopt [名字] [老朋友]`、`/adopt off` | 把一位队友接上玩家自己的大模型，还可以让他就是玩家的某位老朋友；不写名字就查看状态 |
| `/bc [层]`、`/ds [层]`、`/cc [层]`、`/it [层]` | 随时带队进血色城堡、恶魔广场、赤色要塞、幻影寺院，不用门票 |
| `/siege`、`/siege defend`、`/siege status`、`/siege stop` | 随时开攻城战，攻或守 |
| `/leader` | 当前角色当正义联盟的盟主 |
| `/guilds`、`/ally [战盟]`、`/recruit [名字]` | 查看电脑战盟、结盟、招人 |
| `/soccer [1-11]`、`/soccer off` | 和电脑玩家踢足球 |
| `/gather`、`/gather off` | 把电脑玩家叫到当前地图 |
| `/pvp`、`/pvp on`、`/pvp off` | 玩家互相攻击的开关 |
| `/look [名字]` | 查看别人身上的装备、等级和加点 |
| `/evolve` | 等级到了直接转职，不做任务，不要物品 |

原有的 `/war` 也能向电脑战盟宣战，不写名字就是向邪恶联盟宣战，还不是盟主的先当上正义联盟的盟主；`/language` 能选中文，`/add`、`/get`、`/set` 能写中文的属性名（`StatNames.cs`）。GM 命令没有改，设置里多打开了 `/setmasterlevel` 和 `/setmasterleveluppoints` 两条。

## 容易弄错的规则

- **电脑玩家不作弊：** 技能、加血和药水都要付和真人一样的代价。出手的间隔等于客户端里那个动作的长度（`AttackPace.cs`），新技能有自己的动作就加进那张表。有些技能在客户端里还要等几秒才能再用（`skill_eng.bmd` 的 `Delay`），服务端的数据里没有，也写在那个文件的 `Cooldowns` 里。已知的例外：队友买东西缺钱时补足，刚进固定班底时白送一身点好的装备，跟着玩家换地图不花钱，箭自动补，药水喝光又没钱时白送。
- **转职：** 电脑玩家不做任务，到 200 级和 400 级自动转职，220 级的英雄任务也自动算完成（每级多 1 点，骑士才能学毁灭一击），和 `/evolve` 给玩家的一样。真人玩家做任务，或者用 `/evolve`，任务物品只在商店卖。
  `2026-12-27-quest-items-only-in-the-shop.sql` 和 `make-shops.pl` 要一起用，否则任务做不完。
- **宝石：** 灵魂宝石一级一级升到 +15，生命宝石升到追 28，卓越宝石（原来没用的 14 组 161 号）把普通装备变成卓越，
  “刷新卓越属性”（14 组 160 号）把卓越属性重新随机，都是 1 到 3 条，戒指和项链是 3 到 6 条（`RandomExcellentOptions.cs`，6 条是一件装备能有的全部）。
  它砸在套装的部件上，把这一件自己的属性升到高的那一档，不随机；已经是高档的不能用。
  套装宝石是新加的 14 组 200 号，把普通装备变成远古套装的一件，能属于两套的再砸一颗换成另一套；哪些装备能成套，服务端看数据库，客户端看自己的 `ItemSetType` 文件。
  上限在 `2026-12-27-upgrades.sql` 里。客户端自己也检查，要一起改 `client-items.pl` 和 `JewelTargets.cpp`（移到装备上显示绿色还是红色也看它）。
- **买下才揭晓：** 商店里的卓越首饰带一条固定的卓越属性，只用来定价，买下时换成随机的 3 到 6 条（`UnknownExcellentOptionsPlugIn.cs`），客户端在商店里只显示“？？？”。
  所以商人的货里只要是卓越的，买到的属性都会变。摩斯的货、价格和机会都在 `2026-12-28-unknown-excellent-items.sql`，不要改代码里的默认值，原版的测试会查。
  33 种问号防具（每个职业的每个部位一种）是新加的 13 组 200 到 234 号，编号是 200 + 5 × 职业 + 部位。客户端的名字、样子和价格在 `client-items.pl`，改一处要两处一起改。
- **赌套装：** 799 号商人“远古套装”和摩斯用同一个插件，货是 13 组 235 到 269 号，编号是 235 + 5 × 职业 + 部位，奖励组也写在摩斯的设置里。
  首饰是 270 到 283 号，编号是 270 + 2 × 职业 + 部位（0 戒指，1 项链，召唤术士没有项链）。有些首饰同时属于两套，服务端看问号首饰的职业，选这个职业穿得了的那套（`RandomAncientSet.cs`）。
  重新执行 `2026-12-28-unknown-excellent-items.sql` 会清掉这些奖励组，之后要按顺序再执行 `2026-12-28-unknown-set-items.sql`、`2026-12-29-unknown-set-jewelry.sql`、`2026-12-29-merchants-further-apart.sql`（第一个会把商人放回原来的位置）和 `2026-12-30-better-unknown-set-armor.sql`（防具的机会和装备的等级成正比，首饰不变）。
  客户端和服务端按编号认同一套：原版数据里有一套（Karis）两边编号不同，这个 SQL 改过来了。套装的中文名在 `tools/zh-client/legacy.tsv` 的 `set` 行，要和服务端的一样，手册的表也用这些名字。
- **新套装：** 自己设计的 11 套，客户端的套装编号 50 到 60，为什么这样设计见 [新套装](docs/新套装方案.md)。部件和加成写在两处，要一起改：`2026-12-30-new-sets.sql`（龙炎那一档防具在 `2026-12-30-set-armor.sql`，第 4 件的武器在 `2026-12-30-set-weapons.sql`）和 `client-items.pl`，改完用 `effects/compare.sh` 核对，再用 `fight/run.sh` 实战量一遍（都在 `.claude/skills/test-in-game/scripts`）。
  每一件还有自己的一条属性，在 `2026-12-30-single-part-bonus.sql` 和 `client-items.pl` 的 `@part_bonuses`，也要一起改。
  只能用套装宝石做。服务端看套装的属性是不是“随机加上，几率是 0”（`AddsRandomly` 和 `AddChance`），是的就不掉落，也不从赤色要塞给（`DropRules.IsDroppableAncientSet`），所以不要改这两个值。整套都没有单件属性的也不掉落。
  重新执行 `2026-12-28-unknown-set-items.sql` 也会把它们放进“远古套装”那里赌。
- **传承的套装：** 7 到 11 组的 62 到 72 号，客户端的套装编号 39 到 49，都在 `2026-12-30-inherited-sets.sql`。原版是商城租的装备，不能升级，坏了就没了；现在照着样子相同的那套（62 对 6，67 对 1……）补成普通装备。
  客户端看到 `luckyItem` 这个标记就当成租的：没有价格，不能砸宝石。去掉标记的是 `client-items.pl`，SQL、它和 `make-shops.pl` 三个要一起运行。
  它们不打开 `DropsFromMonsters`，电脑玩家就不会买。重新执行 `2026-12-28-unknown-set-items.sql` 会把它们也放进“远古套装”那里赌。
  这些套装没有“套装加成”（`BonusOption` 是空的）：代码里给装备加这条属性以前要先看有没有，不然谁穿上谁就进不了游戏。
  商店里套装的耐久要加 20，卓越首饰加 15（`make-shops.pl`），否则新买的看着像旧的。
- **价格：** 宝石价格在 `2026-12-27-jewel-prices.sql`、`2026-12-27-upgrades.sql` 和 `2026-12-28-cheaper-jewels.sql`（后面的覆盖前面的），客户端的在 `client-items.pl`，两边要一样，否则显示的和扣的不同。
  别的价格客户端也是自己算：买价、卖价和修理费在 `ZzzInfomation.cpp` 的 `ItemValue` 和 `ZzzInventory.cpp` 的 `CalcRepairCost`，已经改成和 `ItemPriceCalculator.cs` 一样，算价格用的等级在 `client-items.pl`。
  改了任何一边，或者商店多了新货，就运行 `.claude/skills/test-in-game/scripts/prices/compare.sh`，它把两边全部比一遍。
  商人收购只算到 +6，也不算翅膀的追加；这条规则服务端在 `ItemPriceCalculator.cs`，客户端在 `ZzzInfomation.cpp` 的 `ItemValue`。
  翅膀按原价除以一个数，买、卖和修理都是：一代 44，二代 28，三代 10。服务端在 `2026-12-29-cheaper-wings.sql` 和 `2026-12-29-fairer-shop-prices.sql`（用一代翅膀的两个合成，成功率的除数也跟着改），客户端是 `ZzzInfomation.h` 的三个 `…WingPriceDivisor`，两边一起改。
  别的调整过的价格也在 `2026-12-29-fairer-shop-prices.sql` 和 `2026-12-29-panda-and-sphere-prices.sql`，印章的在 `2026-12-30-seal-prices.sql`。客户端先看 `Data/Items` 里的 `buyPrice`（`client-items.pl` 写的），没有才自己算，所以固定的价格写在那里就行，不用重新编译；
  随数量或等级变的（攻城药水、精华药水、宠物灵魂、洛克之羽、战士指环）写在 `ItemValue` 里。商店的价格不要比自己合成贵太多：合成必定成功，太贵就没人买现成的。
- **效果和说明一致：** 物品的说明是客户端写的，真正的效果在服务端的数据库里。两边不同时改服务端（`2026-12-30-effects-like-the-descriptions.sql`、`2026-12-30-weaker-cape-of-lord.sql`），照改会影响平衡的先问用户。说明自己写错的，文字在 `client-items.pl` 里改。
  改了物品、套装或属性的数值，就运行 `.claude/skills/test-in-game/scripts/effects/compare.sh`，它把装备、翅膀、各种属性、套装、药水、印章和宠物全部比一遍，`known` 开头的是故意留着的不同。
  翅膀、披风、戒指和项链每加 1，需要的等级高 4（二代翅膀高 5），服务端的在 `2026-12-30-required-level-of-upgrades.sql`。客户端会拦住玩家，电脑玩家没有客户端，全靠服务端这条；
  已经穿着的不会脱下来，换下来以前先确认新的穿得上（`BotEquipmentHandler.TryApplySwapAsync`）。
  状态图标的中文名由 `ZhClient.cs fill` 换成用掉的那件物品的名字：客户端自带的是另一套译名，神力印章的图标原来叫“神圣印章”。
  服务端的防御力（`DefenseFinal`）是说明里数字的一半：说明写 +60，数据库里是 30。
  攻城药水只对城门和石像多打 20%，用的是 `GateAndStatueDamageBonus`，不是 `AttackDamageIncrease`。
- **能不能卖：** 服务端看数据库的 `IsSellableToNpc`，客户端看自己的 `Data/Items`，两边要一起改，否则玩家卖不掉又没有提示。商店里卖原版的商城物品时要检查这一条：
  能戴、能骑的在 `2026-12-29-sell-worn-shop-goods.sql`、`make-shops.pl` 的最后和 `client-items.pl` 的 `allow_selling` 里打开了。
  看商人在卖什么的设置要写在 `make-shops.pl` 里：新安装时，商店在所有的设置之后才建好。
- **经验：** 255 级以后原版多要的经验去掉了，做法是打怪多给经验（`HighLevelExperiencePlugIn.cs`，`2026-12-27-high-level-experience.sql`）。
  不要改经验公式：客户端按原版公式自己算经验条，改了会显示错，现有角色的等级也对不上。
- **地上的钱：** 组队时按经验分，每个人看到的是自己那份（`DroppedMoney.GetAmountFor`）。改分钱的规则，显示的数要一起变。
- **掉落：** 只掉卓越装备、宝石、药水和金币，其余都在商店卖。要停掉一样掉落，先确认商店有卖。
  卓越掉落是从所有 `DropsFromMonsters` 的物品里抽，不管它能不能卓越，所以魔法书曾经混在里面。
  `2026-12-28-only-excellent-gear-drops.sql` 把不能卓越的都关掉了；新加的物品不能卓越，就不要打开 `DropsFromMonsters`。药水和宝石有自己的掉落组，不受影响。
- **捡装备：** 电脑玩家只捡自己能穿、又比身上好的卓越装备，捡到就穿上。掉的都是 +0，所以卓越和普通的比，+6 以内的等级都不算（`BotEquipmentHandler.cs` 的 `IsBetter` 和 `TryPlanSwap`），
  否则身上那件点过几级，就几乎什么都不要；身上的在 +9 以内，捡到就直接换上。要点几级才更强的（身上的更高，或者是玩家的队友）只比底子，不算等级（`GetBaseScore`、`PlanTreasureSwap`），先背着，回城点好再穿（`BotOutfitter.WearTreasuresAsync`）。
  值不值得点先算账（`BotUpgradePlanner.cs`）：点到比身上强要用几颗宝石，花的不能超过手上钱的一半；30 级以内就要换代的最多点到 +6。换代看的是照计划 30 级以后会穿什么（`BotGearPlanner.ChooseCandidates`），只算商店买得到的。宝石和玩家的职业能用的装备，电脑玩家先让 20 秒，玩家走出 12 格就不再等（`ItemPickupHandler.IsLeftToPlayer`）；
  几位队友都想要一件，先给最合适的那位 10 秒（`IsLeftToTeammate`、`BotEquipmentHandler.SuitsBetter`）：共用的装备先给法师、剑士、弓箭手和召唤术士，再给魔剑士、圣导师和格斗家，然后看谁身上的差。
- **队友点装备：** 只有玩家的队友和固定班底会接着点（`BotJewelHandler.PerfectGearAsync`），而且要开着“必定成功”。点到多高看等级（`GetGoal`）：200 级以下 +7、追 12，400 级以下 +9、追 16，再往上 +15、追 28。30 级以内就要换代的停在 +6，也不砸生命宝石（`BotUpgradePlanner.IsSoonOutgrown`）。
  宝石用自己赚的钱买，系统不补，每次回城至少留一半（`BotOutfitter.GetSavings`）。
  刚进固定班底的例外（`OfflinePlayer.IsNewRegular`）：照同样的规则买一轮、点到底，全部白送，自己的钱不动，只送这一次。所以新来的和一直跟着玩家的差不多强，纯智力的弓箭手也直接穿着整套来。以前就在班底里的不补。
  别的电脑玩家只为捡来的卓越装备买宝石，点到比身上强就停。身上的还是老规矩：没有幸运的到 +7，有幸运的到 +9，再往上去玛雅哥布林那里合成。
  追加越高，要的力量越多，所以砸宝石以前要算砸完以后还穿不穿得上（`GetCopyWithHigherOption`、`UpgradedCopy`），不能只看现在，否则脱下来就穿不回去。
- **加血和攻击的技能：** 弓箭手有两个同一类型的恢复技能：治疗术补生命，220 级学的防护值恢复只补防护值。看它恢复的是哪个属性（`HealingHandler.FindRegenerationSkill`），不要只看类型，否则生命一直补不上来。
  魔剑士拿法杖时，烈焰强击这些要用剑的技能不能放（`BotProgression.HasWeaponForSkill`）。
- **挑队友：** 先来一位加血的，再从等级接近的人里补队里没有的职业，几种职业谁先来是随机的（`BotTeamPicker.cs`）。加血的精灵和敏捷弓箭手算两种。
  魔剑士没有特色，别的职业都没有合适的人才来。智力型魔剑士拿法杖放魔法，看着就是法师，队里有他就不再来法师（`BotBuild.GetRole`）。
  职业的叫法写在 `PlayerMessage` 的 `ClassName_…` 里，一条可以写几个，第一个用来显示。
- **电脑玩家的名字：** 精灵和召唤术士是女的，别的职业是男的（`BotBuild.IsFemale`），名字要合适。中文名单在 `server/settings/bot-names`，分通用、男、女三个文件，用 `build.pl` 写进设置；
  英文名里只适合一种性别的在 `BotNameGenerator.cs` 的 `MaleParts` 和 `FemaleParts`，两处加了新的，`rename.pl` 里也要加。
  加点路线和穿法都跟着名字走，所以给已有的电脑玩家改名要用 `rename.pl`：它只挑路线和穿法不变的名字，不要直接改数据库。
- **电脑玩家加点：** 走哪条路线按名字定，一直不变（`BotProgression.GetBuilds`）。升级的点数先补技能要的（`BotSkillPlanner.cs`）和装备要求的力量、敏捷（`BotGearPlanner.cs`），剩下的才按路线分，加过的不收回。
  给技能留的点数，最多比路线本来分的多出全部点数的 15%，要得少的技能先学；只算用得上的技能（拿剑的魔剑士不为魔法加智力），路线的主属性不算，它自己会加到。
  以前没有这一条，圣导师的路线只分 2% 给智力，所以除了一开始就会的斗气，什么都学不到。加新的路线或者新的职业时，用 `BotGearPlannerTests` 里的测试确认技能学得到。
  规则只管以后得到的点数，所以这以前就有的圣导师由 `2026-12-30-energy-for-dark-lords.sql` 把一部分体力换成智力。
  三分之一的加血弓箭手是**纯智力**的（`BotBuild.IsPureSupporter`）：九成点数加智力，力量和敏捷只够穿一套轻便的防具，再留 5% 备用（`GetReservedPoints`）。
  防具只穿风、精灵或女神（12 到 14 号），点数够穿的里面喜欢哪套，按名字定；点数还不够时先穿藤或天蚕（10、11 号）。商店没有卓越和远古的，她们就和玩家一样，买普通的部件，再买宝石自己砸：一半用卓越宝石，一半用套装宝石（`BotStyle.PrefersAncientSet`、`BotJewelHandler.GetPartsForTreasures`），
  宝石用自己的钱。穿上以后不捡别的防具，免得拆散一套。给力量和敏捷留点数时，算的是砸完宝石以后的要求。这以前就有的由 `2026-12-31-pure-energy-elves.sql` 改过来。
  别的加血弓箭手也例外：不为弓弩多花一点，只拿现有点数拿得起的，防具也挑省点数的，因为加血、加攻击和加防御都看智力。所以他们的弓弩差一点是正常的。
  手里没有武器时，什么武器都算更好（`BotEquipmentHandler.GetWeapon`）。以前有些弓箭手让盾牌占了弓的位置，再也换不回来。
- **队友买宠物：** 也只有玩家的队友和固定班底（`BotPetHandler.cs`）。打怪的只买小恶魔，加血的弓箭手只买守护天使。
  更强的（恶魔、幼龙骨架、守护精灵、熊猫、独角兽）留给玩家，否则人人都有就不稀奇了。以前戴上的由 `2026-12-30-simple-pets-for-bots.sql` 换掉。
  不买坐骑：有些技能骑着放不了，有些活动也不让骑。宠物不修，剩不到四分之一就换新的。
- **阵营：** 正义联盟是玩家这边，邪恶联盟是对手。同队、同战盟、同联盟互相打不到。
- **打断：** 客户端在角色被推开和做受击动作时不接受操作，再推一次就重新计时，掌心雷每一下都推人，电脑玩家当时每 0.5 秒放一次，
  所以曾经让玩家一直动不了。现在一个玩家 3 秒内最多被打断一次（`InterruptionGuard.cs`），赤色要塞里卫兵爆炸推人也算在内。新的推人技能要走 `MoveRandomlyAsync`，不要直接移动玩家。
- **活动时间：** 血色城堡、恶魔广场、赤色要塞和幻影寺院的定时开放默认关掉（`2026-12-28-no-timed-blood-castle-devil-square.sql`、`2026-12-28-no-timed-chaos-castle.sql`、`2026-12-31-no-timed-illusion-temple.sql`），随时能进。关掉时 `/startbc`、`/startds`、`/startcc` 和 `/startit` 用不了。
- **赤色要塞：** 原版拆掉队伍，大家互相打。用 `/cc` 进去队伍不拆，同队就是同伴（`MiniGameContext.AreAllies`）：打不到对方，可以互相加状态，卫兵打光就一起赢，奖励给玩家。
  走原来的入口，或者 GM 的 `/testevent`，仍然是原版的规则。地板要塌，或者旁边有卫兵而一炸就会掉下去时，电脑玩家往中间走（`GetRefuge`）。
  卫兵只看得到 7 格，玩家身边没有卫兵时，队友自己去找剩下的（`TryAdvanceWithTeamLeaderAsync`）。骑着兽角进不去，电脑队友会先收起来，出来再骑上。
- **幻影寺院：** 原版把进来的人随机分成两队。用 `/it` 进去队伍不拆，就是盟军；对手由 `BotTempleHandler.cs` 从邪恶联盟叫来，人数和玩家的队伍一样，等级最接近。没有对手时怪物照样有。
  每队派一个离圣物最近的去拿，拿到就送回自己的仓库，路上不打架（`OfflinePlayer.IsOnEventErrand`）；对面拿着圣物时，两个人去追，别的照常打。走路在 `BotNavigator.Temple.cs`。
  圣物谁拿着，小地图上人人看得到，所以电脑玩家知道它在哪不算作弊。开始前和结束后互相不打（`BotPvpRules.cs`，赤色要塞也一样），否则大家等着出去的那一分钟，对手会来打队友。走别的入口仍然是原版的规则。
- **报复：** 电脑玩家在野外被玩家打死，复活以后回来找他（`BotRevenge.cs`、`BotNavigator.Revenge.cs`）：先回到倒下的地方，走不到就照付钱传送过去（失落之塔的每一层都互不相通），再到附近最多 4 个地方找。
  最多找 5 分钟；玩家死了、换了地图或者下线就算了。30 分钟里被同一个人打死第 4 次，就不再回来，还会避开那一带。回来以后打不打得到，仍然守「人数相等」和 `BotPvpRules` 的规矩。盟战里不算。
- **人数：** 野外打架和守城时，两边人数相等。
- **怪物的位置：** 地图按 8×8 格的区域找附近的怪物，走动中的怪登记在目的地。原版里中途被冻住或推开的怪仍然登记在目的地，范围技能就打不到它，
  现在停下或被推时改回实际的位置（`Monster.StopWalkingAsync`、`BucketAreaOfInterestManager.cs`）。新代码要停下怪物，就走这两个方法。
- **谁在线：** 电脑玩家只在玩家所在的地图出现（`BotPopulation.cs`，设置里的 `PopulationOnDemand`），平时只有 8 位盟主在线：
  盟主全下线的话战盟会被卸载，编号就变了。新功能要用电脑玩家时，先从 `BotPopulation` 叫人，不要只在在线的人里找。
- **AI 队友：** 大模型只管说话和五个决定（加点、武器、穿法、套装、首饰），动作仍然自动。游戏是 MCP 客户端，大脑是玩家自己运行的程序。
  整体怎么做的见 [架构](docs/AI队友的架构.md)。接口写在 [接入说明](docs/接入AI队友.md) 和 `OpenMU/src/TeammateBrain/Readme.md`，改了要两处一起改；旧的大脑会用不了时才增加 `version`。
  服务端不能有存密钥的地方。老朋友档案由大脑提供（`tools/brain/friends`），认领时存进数据库。记忆在数据库的 `teammate` 里，和游戏数据一起备份。
  老朋友的记忆按「玩家的账号 + 朋友的名字」共用，不管用哪个角色；加点和穿法的决定每个角色各存各的。
  管理后台的「AI 好友」页面（`TeammateOperations.cs`）能查看、导出、导入和删除，删除前先存一份到 `server/backups/friends`。
  聊天是私人的：不写进操作记录，也不开放给 MCP 工具。导出文件的格式改了，旧文件读不了时才增加 `TeammateFile.cs` 里的版本号。

## 改代码时

- 提交或推送前照 [before-commit](.claude/skills/before-commit/SKILL.md) 做，玩家看得到的改动先照 [test-in-game](.claude/skills/test-in-game/SKILL.md) 进游戏看一遍。
- 和游戏有关、代码里看不出来的事写进 [项目备忘](docs/项目备忘.md)：故意没改的、决定不做的、还没验证的、东西从哪来。不要只记在助手自己的记忆里。个人信息不写进来。
- 原版的 `OpenMU` 和 `MuMainSrc` 里各有一份自己的 `AGENTS.md`，写代码的规矩以它们为准。
- 在 `OpenMU` 或 `MuMainSrc` 里改，新文件先 `git add`，再运行 `tools/make-patches.ps1` 重新生成补丁。不要手改补丁。
- 加了玩家看得到的功能，就在 [功能列表](docs/功能列表.md) 加一行，再写进 [命令手册](命令手册.html)，重要的也写进 README 的「和原版有什么不同」；要改过的客户端才有的标 ★。
- 两个 fork 的 `main` 和补丁内容一样（`OpenMU`、`MuMainSrc` 里的远程 `fork`）。推送前先问用户，用 `git -c push.negotiate=true push fork main`，否则会重传整个项目。
- 什么时候升级到新的原版，写在 [README](README.md) 的「什么时候跟着官方升级」。升级的步骤：
  1. 在 `OpenMU` 和 `MuMainSrc` 的 `main` 里合并官方的新代码，解决冲突，跑测试。客户端取正式版的那个提交。
  2. 更新两个 `base.txt`、`tools/setup-common.ps1` 里客户端的下载地址和校验值，以及 README 里的版本表，重新生成补丁。
  3. 从头装一遍，进游戏试登录、商店、宝石、`/team`、`/look` 和攻城。
  4. 用旧版的存档试一次 `update.ps1`。它还不会换客户端程序：官方的客户端换了版本，就要在这里加上，或者在安装说明里写清楚怎么换。
  5. 两个 fork 和这个仓库一起推送，保持同一个版本。
- 文字写进 `.resx`，不写死在代码里：`PlayerMessage` 要补英、中、西、葡四种，`PlugInResources` 要补英、中两种。`*.Designer.cs` 要手动改。
- **改存档要让别人也能用：** 用户说“把我的队友改成……”这类话，先想别人会不会也需要。会的话，写成规则（代码），再加一个能重复执行、按条件找人、不写死角色名的 SQL，然后用到这份存档上。
  只有个人喜好（自己的角色叫什么、这次换谁进队）才直接改，这种不放进仓库。
- 改数据库前先停服务端（`tools/stop-server.ps1`）并备份。恢复用 `restore.ps1 -Backup 文件`，它会先另存现在的状态。改设置就新建一个带日期的 SQL 文件，不要改旧的：别人的存档已经执行过，改了也不会再执行。
- 插件设置是 JSON 文本，不要转成 `jsonb`：它会打乱顺序，而服务端要求 `$id` 排第一。
- `.ps1` 和 `.cmd` 用 CRLF 换行；含中文的 `.ps1` 要带 BOM，否则 Windows PowerShell 5.1 读成乱码。
- 编译会改动 `BasicModelConverter.Generated.cs` 和 `src/Web/Map/wwwroot/js`，不要提交。

## 不能放进仓库

- 密码、大模型的密钥、`tools/brain/brain.json`、老朋友档案（`tools/brain/friends`）和 `server/db.env`、数据库备份、导出的 AI 好友、写好的邀请（`邀请-*.md`，里面有地址和账号名）、个人信息。
- 游戏素材和编译好的客户端（`docs/images` 里给 README 用的截图除外）：素材归 Webzen，MuMain 没有写许可证。
- 别人没有写许可证的译文。界面中文是我们自己从英文翻的，在 `tools/zh-client/interface/*.own.tsv`，补译时也不要照抄别处。
