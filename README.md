# openmu-solo：单机奇迹 MU

一个人在自己电脑上玩《奇迹 MU》第六季，队友、对手和攻城战的双方都由电脑玩家扮演。

服务端基于开源项目 [OpenMU](https://github.com/MUnique/OpenMU)，客户端基于
[MuMain](https://github.com/Mutizens/MuMain)。我们对两者的全部改动都在这一个仓库里：
源码补丁、数据库设置、商店和汉化脚本、中文手册，还有一键安装脚本。原版代码和游戏素材不在这里，安装时从官方来源下载。

想看改过的源码，可以直接看两个 fork 的 `main` 分支：[服务端](https://github.com/kouxing2000/OpenMU)、[客户端](https://github.com/kouxing2000/MuMain)。内容和这里的补丁一样。

## 开始玩

在 Windows 10 或 11 上，进入这个文件夹，打开 PowerShell 运行：

```powershell
powershell -ExecutionPolicy Bypass -File setup.ps1
```

它会下载并装好数据库、服务端和客户端，再把快捷方式放到桌面。存档可以随时备份和恢复。
详细步骤、声音、汉化和常见问题见 [安装说明](docs/安装说明.md)，游戏里的命令见 [命令手册](命令手册.html)。
改了什么、怎么一步步重现，见 [AGENTS.md](AGENTS.md)，编程助手也能照着做。

## 和原版 OpenMU 比，多了什么

- 电脑玩家有战盟和两个敌对联盟，能打盟战、踢足球、陪你攻城和守城。
- `/team` 召来一支小队，跟着你练级、回城买东西、进血色城堡和恶魔广场。
- 新角色输入一次 `/team 3`，就有三个固定伙伴一起从头升级、换装备，以后进游戏自动归队。
- 每个电脑玩家有自己的加点、套装和武器，会买装备、学技能、升级首饰。
- 电脑玩家的名字中英文混着来，像真人起的网名。
- 几百个电脑玩家只在你所在的地图出现，组队、盟战和攻城时再临时叫来，服务器不累。
- `/siege` 随时开一场攻城战，不用等每周的固定时间。
- `/pvp` 开关玩家之间的战斗，`/look` 查看别人的装备。
- 勇者大陆有一排商店，卖各职业的全部装备、技能书、宝石、药水和转职任务物品。

默认设置适合一个人慢慢玩：经验 50 倍，255 级以后不再突然变慢，宝石掉率 100 倍，平均 20 只怪掉一件卓越装备，合成必定成功。都可以在管理后台改。

## 什么时候跟着官方升级

我们不追官方的每一个提交，而是隔一段时间整体升级一次：

| | 现在基于 | 什么时候升级 |
|---|---|---|
| 客户端 MuMain | 正式版 [v1.51.0](https://github.com/Mutizens/MuMain/releases/tag/v1.51.0)，2026 年 12 月 2 日 | 官方发布下一个正式版以后 |
| 服务端 OpenMU | 2026 年 12 月 26 日的代码（[`c61042b3`](https://github.com/MUnique/OpenMU/commit/c61042b3d4c6bd7caa4d29ed1f09fddf6f9a27ee)） | 和客户端一起升级，取当时最新的代码；官方修了安全问题，或者修了我们也有的严重错误时，单独提前升级 |

每次升级都先合并官方的代码，跑完测试，从头装一遍，再进游戏试过，然后才公开。
两个 fork 和这个仓库一起更新，所以三处总是同一个版本。

在那之前，GitHub 会在 fork 上显示“落后官方多少个提交”。这是正常的，只表示官方有了更新，不影响玩。

## 文件夹

| 位置 | 内容 |
|---|---|
| `setup.ps1` | 一键安装 |
| `friends.ps1` | 让朋友加入，默认关着 |
| `launch.ps1`、`start-server.cmd` | 打开游戏或管理后台，服务端没开就先启动 |
| `patches/openmu` | 服务端的改动，按功能分成 6 个补丁；`base.txt` 是对应的原版版本 |
| `patches/mumain` | 客户端的改动，同上 |
| `tools/make-patches.ps1` | 改过代码以后重新生成补丁 |
| `server/settings` | 数据库设置，每个 SQL 文件开头写了用途；先停服务端再执行 |
| `server/settings/bot-chat` | 电脑玩家的中文台词，改完用 `build.pl` 生成 SQL |
| `server/settings/bot-names` | 电脑玩家的中文名单，新生成的电脑玩家约四分之三从这里取名 |
| `tools/shops` | 生成商人和他们的货 |
| `tools/zh-client` | 客户端汉化：词表和编译脚本 |

安装时还会多出 `OpenMU`、`MuMain`、`downloads` 三个文件夹和 `server/db.env`，它们不归 git 管。

## 许可证和版权

这个仓库里自己写的脚本、设置和文档用 MIT 许可证，见 `LICENSE`。
`patches/openmu` 是对 OpenMU 的修改，沿用它的 MIT 许可证，见 `patches/openmu/LICENSE`。
`patches/mumain` 和 `tools/zh-client` 里引用的 MuMain 代码和界面原文归它们的作者所有。

《奇迹 MU》的名称、画面、声音和其他素材归 Webzen 所有。仓库里没有任何游戏素材，
这不是官方项目，和 Webzen、OpenMU、MuMain 的作者都没有关系，只供个人学习和单机娱乐。
