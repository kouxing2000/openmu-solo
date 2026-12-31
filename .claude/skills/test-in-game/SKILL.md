---
name: test-in-game
description: 在真的奇迹 MU 客户端里实测这个仓库的改动：启动服务端和游戏、登录、发命令、看画面和日志、最后收拾干净。只要用户说“进游戏试试”“实测一下”“帮我测测”“看看好不好用”“截张图”，或者改动是玩家看得到的（电脑玩家的行为、聊天命令、攻城、活动、商店、宝石、客户端窗口和文字、AI 队友），就用它，哪怕用户没有明说要开游戏。单元测试全部通过也不能代替它。也用来查玩家在游戏里碰到的怪现象。
---

# 进游戏实测

测试通过只说明代码没坏。队友站在安全区不动、贴得太近、复活点太近，这些都是进了游戏才发现的。

先把能不看画面就查的都查完，进游戏只看非看不可的，一次看完。要看画面时，先用脚本开客户端（第 3 步），它不占用屏幕。
玩家用的那个客户端不认后台点击，测它就要占用整个屏幕，用户这段时间不能用电脑。

## 1. 先想好看什么

写下三到五条看得见的结果，比如“输入 `/team 2` 后，10 秒内来两个队友，跟着我走”。每条先问一句：能不能从别处看出来？

| 想知道 | 不用看画面的办法 |
|---|---|
| 命令执行了没有、有没有报错 | 服务端日志 |
| 电脑玩家在哪、有多少 | 管理后台的在线玩家和实时地图，http://localhost |
| 存进去了没有 | `bash .claude/skills/test-in-game/scripts/db.sh query 'select …'`，只能读，不会改到存档 |
| 数值对不对 | 单元测试 |
| 客户端显示的价格和服务端收的一样吗 | `scripts/prices/compare.sh`，见下面 |
| 物品的效果和说明写的一样吗 | `scripts/effects/compare.sh`，见下面 |
| 队友捡东西、出手快慢、升级装备 | `scripts/team-test.js` 和 `scripts/gear-changes.sh`，见下面 |
| 命令、队友和活动从头到尾顺不顺 | 用脚本登入一个测试角色，见下面 |

**用脚本登入角色：** 原版服务端自带一个测试接口。先 `export OPENMU_ACTOR_PORT=55999`，再从这个终端运行 `start-server.cmd`，它就在本机的这个端口听命令，一行一个 JSON：
`{"cmd":"spawn","actor":"账号名","slot":3}` 登入，`say` 发聊天和命令，`walk`、`attack`、`skill` 动手，`state` 看位置、队伍和周围的怪，`events` 看发生过什么，`stop` 退出。
写法见 `OpenMU/src/GameLogic/TestActors/ActorProtocolHandler.cs`。它不用密码，所以测完要重启服务端，不留着这个端口。

**现成的脚本**，都在 `.claude/skills/test-in-game/scripts`，从仓库根目录运行：

- **带队实战**，改了队友的打法、捡东西、买装备或升级以后用。要先开上面的测试接口：
  `FIGHT=1 TOWN=20 node .claude/skills/test-in-game/scripts/team-test.js testgm 3 4 130 亚特兰蒂斯3`
  意思是用这个账号第 4 个位置的角色带 4 个队友打 130 秒，再回城 20 秒。它报告宝石和装备掉在地上多久才被捡走、怪是谁打的，还有每个队友两次出手隔多久。
  不同等级的账号可以同时各带一队。掉宝石靠运气，次数少就多打一会儿，不要凭一两颗下结论。
- **队友的装备变了什么**，和某个备份比：`bash .claude/skills/test-in-game/scripts/gear-changes.sh server/backups/文件.dump 名字 名字`。
- **比价格**，改了任何一边的价格规则、`client-items.pl`，或者商店多了新货以后用：`bash .claude/skills/test-in-game/scripts/prices/compare.sh`。
  它用两边自己的代码，把全部商品的买价、卖价、修理费和耐久各算一遍，不到一分钟，只读不改。服务端要先编译成 Release，客户端的源码和编译工具也要在。
  `NOT OK` 的那几行写着显示多少、实际收多少。以服务端为准，改客户端。
- **比效果**，改了物品、套装或属性的数值，或者加了新装备以后用：`bash .claude/skills/test-in-game/scripts/effects/compare.sh`。
  它把客户端说明里的数字和服务端算出来的全部比一遍，十几秒，只读不改。这里以说明为准，改服务端的数据库。
  药水、卷轴、印章、宠物和戒指是按中文说明里的关键词认的，说明换了写法就在 `compare.js` 的 `topics` 里加一个。没有数字的说明，还有再生和镶嵌里“加体力”写成“加生命”这种，要自己看。
  `known` 开头的是故意留着的不同。

- 服务端刚启动的一两分钟里，电脑玩家还没准备好，`/team` 会说没有人。
- 活动没打完之前不要发 `/team off`：队友不再是同伴，会在赤色要塞里互相打，那一场迟迟不结束。

剩下的才进游戏看：动作、走位、窗口、文字有没有超出边框、等得久不久。
要录像、截图给别人看，也用第 3 步的办法。

## 2. 准备

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File .claude/skills/test-in-game/scripts/status.ps1
```

它列出服务端、游戏、玩家人数、日志在哪，还有服务端是不是最新的代码。

- **游戏或服务端已经开着，而且不是你启动的，就先问用户。** 用户可能正在玩，关掉或重启都要他同意。
- **`build` 那行是 `OLD`：** 服务端从 `bin/Release` 运行，测试编译的是另一个文件夹。先用 `tools/stop-server.ps1` 停掉服务端，否则文件被占用，再在 `OpenMU` 里编译：
  `dotnet build src/Startup/MUnique.OpenMU.Startup.csproj -c Release -p:ci=true`。要几分钟（物品编辑器有八千多张图片），放在后台。
- **改了客户端：** `status.ps1` 看不出客户端是不是最新的。运行 `tools/zh-client/build-client.cmd`（改动还没进补丁时后面加 `as-is`），退出游戏，先把 `MuMain` 里的 `Main.exe` 和 `MUnique.Client.Library.dll` 另存一份，
  再从 `MuMainSrc/out/build/windows-x64/src/Release` 把新的复制过去。不这样做，测的还是旧客户端。
- **会动到存档的测试**（删除、改设置、换新的数据库结构），先备份：`bash .claude/skills/test-in-game/scripts/db.sh backup before-某事`，某事用英文小写。恢复用 `restore.ps1`。
  `/team` 会改测试账号的班底，电脑玩家也会花钱换装备。不想动存档，就另外开一个 PostgreSQL（写法见 before-commit），把备份恢复进去，停掉平时的服务端，在 `bin/Release` 里带着
  `DB_HOST=localhost:端口`、`LISTEN_IP=127.0.0.1`、`ASPNETCORE_URLS=http://localhost:8099` 和 `OPENMU_ACTOR_PORT=55999` 启动它。先看两个数据库的 `pg_stat_activity`，确认它没连上真的存档。
- 用自带的测试账号，见 [OpenMU 的说明](../../../OpenMU/docs-website/docs/getting-started/test-accounts.md)。不要用用户自己的角色，汇报里也不要写密码。
- 要写真人的地方，比如老朋友档案，用编出来的人。

启动，第一次会先开服务端，大约 20 到 40 秒。如果只开了服务端没开游戏，再运行一次：

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File launch.ps1 -Open game
```

长期开着的程序放在应用的终端标签里运行，这样看得到输出，也关得掉。

## 3. 用脚本开客户端

```bash
cmd //c .claude\\skills\\test-in-game\\scripts\\build-scripted-client.cmd      # 第一次约 15 分钟，放在后台
node .claude/skills/test-in-game/scripts/client/client.js open              # 放在后台，一直开着
node .claude/skills/test-in-game/scripts/client/client.js ask '{"cmd":"login","account":"账号","password":"密码"}' '{"cmd":"select-char","slot":1}' \
  '{"cmd":"say","text":"/team 4"}' '{"cmd":"sleep","ms":8000}' '{"cmd":"picture","out":"team.jpg"}'
node .claude/skills/test-in-game/scripts/client/client.js ask '{"cmd":"stop"}'
```

它是同一份源码编译的，多了一个听命令的口子，设置也是自己的，不动玩家的客户端和设置。命令写在 `MuMainSrc/docs/control-socket.md`：
聊天、走路、打怪、按键、点窗口里的格子和商人、看背包和商店、截图。`record` 只录这个窗口，要有 ffmpeg。

**买卖、换装备和砸宝石**有现成的 `client/items.js`，同样在客户端开着时用，每一步都报告付了多少、得到什么、穿上没有：

```bash
S=.claude/skills/test-in-game/scripts/client/items.js
node $S shop 828                       # 走到这个编号的商人那里，打开商店，列出格子、名字、价格和耐久
node $S buy 36                         # 买第 36 格的
node $S sell 天蚕之盔                   # 卖掉，看显示的和到手的一不一样
node $S wear 女神之盔=2 女神之铠=3       # 穿上，后面是部位：2 头盔，3 铠甲，4 护腿，5 护手，6 靴子
node $S jewel 女神之铠 14 22            # 把背包第 14、22 格的宝石砸上去
node $S make "8 68 0 0 0 1 3 1"        # 用 GM 命令造一件，捡起来
node $S state                          # 身上穿的、背包、金币、生命
```

测试角色的背包多半是满的，换装备前要有放得下旧装备的空位，用掉几颗宝石就有了。
新装备除了穿上看加成，还要退回选角色的画面再进一次：有的错误只在进游戏时才出现。

- 会多出一个游戏窗口。不需要点它，但不能最小化，也不能被完全挡住，先跟用户说一声。
- `select-char` 的位置从 1 数起，数据库里的 `CharacterSlot` 从 0 数起。
- 按 Esc 之前先用 `ui` 看有没有开着的窗口。没有窗口时 Esc 打开菜单，接下来的点击可能点到“切换角色”。
- 改了客户端，要重新编译这一份，再重新 `open`。
- 角色名最多 10 个字节，中文 3 个字。超过了，这个账号的角色列表就打不开。
- 玩家的 `Main.exe` 没有这个口子。要确认的正是玩家拿到的那个文件时，才用下面的办法。

### 只能借用屏幕时

先告诉用户要借用屏幕、大约几分钟、看什么。然后申请 `Main.exe` 的使用权（游戏要先开着，名字才找得到）和全屏控制，等用户同意。
用户可能不在电脑前，等的时候去做别的。没有控制屏幕的工具，就把第 1 步那几条写给用户，请他们照着看。

拿到以后：

- **每次开游戏都先截图。** 窗口的位置每次不一样，以前记下的坐标不能用。画面全黑多半是屏幕睡着了，动一下鼠标。
- **Claude 自己的窗口会盖住屏幕右边一块，点那里游戏收不到。** 点了没反应、鼠标移开了说明还停在原来那件东西上，就拖标题栏把游戏窗口移到最左边。
- **按键要按住 0.15 秒**（`hold_key`），一闪而过的按键游戏收不到。
- **点按钮分三步：** 移过去，按下，停 0.2 到 0.5 秒再松开。登录界面和选角色的画面尤其要这样。
- **“删除”就在“连接”旁边。** 点之前放大看清楚。
- 登录后按回车没反应，是中文输入法拦住了，直接点“确定”。
- 买卖贵重的东西会先问一句，要再点一次“确定”。卖东西是点起来再点到商店的格子里，点在格子下面不算。
- 截图用放大（`zoom`）看小字。几步能连着做的放在一次里，少占用户的时间。

## 4. 在游戏里

**聊天和命令：** 按住回车 0.15 秒打开，等 0.8 秒，输入，等 0.4 秒，再按住回车。队伍说话前面加 `~`。密语是回车、Tab、名字、Tab、内容、回车，之后名字会留着。

**让测试快一点**，写法见 [命令手册](../../../命令手册.html)：

| 想要 | 怎么做 |
|---|---|
| 换地图 | `/move 勇者大陆`，地图用中文名 |
| 物品 | GM 账号的 `/item`，造出来的东西掉在脚边，按空格捡。缺钱就造几件值钱的卖掉 |
| 等级、属性点、金币 | `/setlevel`、`/setleveluppoints` 和 `/setmoney` 默认关着，敲了没反应。先看命令手册里标的是开还是关 |
| 队友、活动、攻城、足球 | `/team`、`/bc`、`/ds`、`/siege`、`/soccer`，看完用 `/siege stop`、`/soccer off` 结束 |
| 看电脑玩家穿什么 | `/look 名字` |

常用的键：C 角色，V 背包，M 传送，P 队伍，G 战盟，T 任务，Esc 菜单。

**容易看错的地方：**

- 电脑玩家只在玩家所在的地图出现，刚到时大约每秒来两个。等 15 秒再说“没有人”。
- 攻城先准备 3 分钟，开打后一般 7 到 12 分钟，最多 30 分钟。血色城堡和恶魔广场大约等 1 分钟。等的时候去看日志。
- 电脑玩家不会因为你红名就来打你，他们只还手。城里的守卫会打红名，要在城里测就换一个角色。
- 点到商人以后窗口没关好，有些命令会说“现在不能用”。换一张地图就好。
- 价格、宝石上限和经验条，客户端和服务端各算各的。画面上的和实际扣的要都看。

每看完一条就记下看到了什么。和预期不一样时先截图，再记下时间去日志里找，不要马上改代码重来。

## 5. 收拾干净

无论测完没有、出没出错，都要做：

1. 游戏里按 Esc，选“退出游戏”。点窗口的 × 有时没用，可以对自己启动的那个进程用 `CloseMainWindow()`。
2. 释放屏幕，告诉用户可以用电脑了。
3. 删掉测试留下的数据、截图和备份。只删这次自己建的，拿不准就先看内容再问。
4. 服务端是自己启动的才停：`powershell -NoProfile -ExecutionPolicy Bypass -File tools/stop-server.ps1`。退出码 0 是停好了，1 是有不止一个，2 是还有游戏连着（停在登录画面也算），3 是一分钟内没停下来。
5. 关掉自己开的终端标签，再运行一次 `status.ps1`，确认和开始前一样。

## 汇报

逐条说第 1 步写的结果：看到了、没看到，还是没测。“没报错”不等于“看到了”。
发现的问题写清楚在哪张地图、用什么角色、做了什么，方便重来一次。
