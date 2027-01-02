---
name: before-commit
description: 提交或推送这个奇迹 MU 仓库之前的检查：并行跑测试、更新说明、在 OpenMU 或 MuMainSrc 里提交、重新生成补丁、核对补丁和代码一致、检查有没有密码和私人信息。只要在这里改完了代码、设置或说明，准备 commit、push、“提交”、“推送”、“收尾”，或者用户问“都测过了吗”、“都提交了吗”、“能推了吗”，就用它，哪怕用户没有提到补丁或检查。升级到新的原版之后也要用。
---

# 提交前的检查

**只给维护这个仓库的人用。** 帮玩家改他自己那一份时不用做，也不要运行 `make-patches.ps1` 和推送，见 [AGENTS.md](../../../AGENTS.md) 的「帮人改自己这一份」。

这个仓库不放原版代码，只放补丁。所以一次改动要提交两遍：先在 `OpenMU`（或 `MuMainSrc`）里提交代码，再在外面提交重新生成的补丁。
漏掉一步不会报错，但别人装出来的就和我们测过的不一样。下面的顺序就是为了防这个。

规矩本身写在 [AGENTS.md](../../../AGENTS.md) 的「维护这个仓库」和「不能放进仓库」，这里只写怎么做。

## 1. 跑测试

```bash
bash .claude/skills/before-commit/scripts/run-tests.sh          # 提交前：全部
bash .claude/skills/before-commit/scripts/run-tests.sh bots     # 写代码时：只看电脑玩家的
```

代码和 `.resx` 都改完再开始，在后台跑（全部约 9 分钟），同时做第 2 步。它把测试分成二十几份同时跑，一边编译管理后台，一边先跑用不到它的测试。最后一行是 `OK` 才算通过。
跑的时候不要自己再编译，也不要另外跑测试：文件被占用，两边都会失败。

- 提交前跑全部。只挑几个跑容易漏：命令、文字和 AI 队友的测试分散在好几个地方。
- 只改了说明、`server/settings` 或脚本就不用跑测试，但脚本和 SQL 要真的执行一次。
  SQL 先在另外恢复出来的数据库上试（`restore.ps1 -Backup 文件 -Database 别的名字`）；要动真的存档，先停服务端并备份。
  新装的玩家是从空的数据库开始的。改动多的时候也试一次：复制 `OpenMU/src/Startup/bin/Release`，把里面 `ConnectionSettings.xml` 的库名全部换掉，
  用别的端口和 `LISTEN_IP=127.0.0.2` 启动一次，再照 `setup.ps1` 的顺序执行设置。完了删掉这个库和复制出来的文件夹，里面有数据库密码。
  已经在玩的人用 `update.ps1` 拿到改动，所以也要对着一份旧存档试，步骤见下面的「像新电脑一样试安装和更新」。
- 改了客户端的代码（`MuMainSrc`），还要跑客户端的测试。先用 `tools/zh-client/build-client.cmd as-is` 编译好，再运行 `.claude\skills\before-commit\scripts\test-client.cmd`。
  它默认只跑我们改过的那几个，别的把名字写在后面；和服务端的测试分开跑，不要同时编译。
  宝石的规则和全部物品的说明在 `test_item_database_files` 里，运行前先 `set TEST_ARGS=-tc=*Jewel*` 或 `set TEST_ARGS=-sf=*test_item_tooltips.cpp`：
  它的其他测试要读源码里没有的游戏文件，会弹出一个错误窗口一直等着。
- 改了价格、商店的货或 `client-items.pl`，就比一遍两边的价格：`bash .claude/skills/test-in-game/scripts/prices/compare.sh`，每行都是 `ok` 才算通过。
- 改了物品、套装或属性的数值，就比一遍说明和效果：`bash .claude/skills/test-in-game/scripts/effects/compare.sh`，没有 `NOT OK` 才算通过。
- 有一百多个测试要一个空的 PostgreSQL，没有设 `OPENMU_TEST_POSTGRES` 就会跳过，算在 `skipped` 里。改了数据库结构时去 GitHub 的自动检查里看结果。
- 没过就先查原因，不要重跑到它过为止。时好时坏的也有原因，常见的是随机生成的角色和电脑太忙：猜一个原因，就故意造出那种情况看它是不是真的失败。
  查不出来的，在汇报里写明是哪一个。
- 只在 GitHub 上失败的，多半是前面的测试留下了东西：那边所有测试在同一个进程里依次跑，这里是分开跑的。用 `--filter` 把可疑的几个类和它放在一起跑就能重现。
  所有情景共用一份游戏设置，测试里要给商人加货就用 `QuestScenario.AddGoodsToMerchant`，它用完会拿掉；改别的设置也要自己改回去。
- 测试通过只说明代码没坏。玩家看得到的改动，还要用 `test-in-game` 进游戏看一眼。

### 像新电脑一样试安装和更新

改了 `setup.ps1`、`update.ps1`、`zh-client.ps1` 或它们用到的东西，还有升级到新的原版以后，都试一次。用单独的文件夹和另外开的 PostgreSQL，不碰玩家的游戏和存档：

1. `bash .claude/skills/before-commit/scripts/export.sh /c/mu-test/openmu-solo` 写出别人从 GitHub 下载到的样子，没提交的改动也算。
2. 用 `initdb` 和 `pg_ctl` 在别的端口开一个数据库，在那个文件夹的 `server/db.env` 里写 `DB_HOST=localhost:端口`、用户名和密码。`pg_ctl start` 的输出要写进文件，接管道会一直等。
3. `.claude\skills\before-commit\scripts\test-install.ps1 C:\mu-test\openmu-solo setup.ps1 -Yes -NoShortcuts -AdminPort 8099`，放在后台。
   它不用这台电脑上已有的工具、git 设置和下载过的包。试更新就把 `setup.ps1` 换成 `update.ps1`，参数是 `-Yes -Separate -AdminPort 8099`：`-Separate` 让它不去停这台电脑上的服务端。
4. `bash .claude/skills/before-commit/scripts/compare-config.sh /c/mu-test/openmu-solo` 比两边的游戏设置。只有安装时间和玩家自己改过的设置可以不同。
5. 停掉那个数据库，删掉文件夹和旁边的 `.cache`：里面有密码，而且一份就有好几 GB。

## 2. 更新说明

只改和这次有关的：

- 玩家看得到的功能：`docs/功能列表.md` 加一行，再写进 `命令手册.html`；重要的也写进 `README.md` 的「和原版有什么不同」。
- 位置或做法变了：`AGENTS.md`，它要保持在 32 KB 以内，Codex 只读这么多。规则变了：`docs/容易弄错的规则.md`。
- AI 队友的接口：`docs/接入AI队友.md` 和 `OpenMU/src/TeammateBrain/Readme.md` 两处一起改。
- 管理后台或服务端的功能：`OpenMU/docs-website/docs`，英文。
- 改动里有给玩家的新文字，就确认 `.resx` 的几种语言和 `*.Designer.cs` 都改了；漏了就补上，再跑一遍测试。

## 3. 在 `OpenMU` 或 `MuMainSrc` 里提交

- 一次提交只讲一件事，因为以后要一件一件地贡献给社区。我们自己的喜好（倍率、价格）和通用功能分开。
- 提交说明用英文，写清楚为什么。`OpenMU` 的格式像 `feat(bots): let a teammate buy other gear at once`。
- 编译会改 `BasicModelConverter.Generated.cs` 和 `src/Web/Map/wwwroot/js`。用 `git add -A` 之后先看一眼 `git status`，别把它们带进去。
- 换行的警告用 `git -c core.safecrlf=false` 去掉。

## 4. 生成补丁并核对

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File tools/make-patches.ps1
bash .claude/skills/before-commit/scripts/check-repo.sh
```

- `make-patches.ps1` 开头的列表决定文件进哪个补丁，没列的都进 `5-game-rules`。新建了文件夹就看一眼要不要加进列表。
- `check-repo.sh` 只读不改，每行是 `ok` 或 `NOT OK`。它把补丁打在原版上，和 `main` 逐个文件比较；还检查 `AGENTS.md` 里的文件数、
  密码和密钥、提交里的邮箱、脚本的换行和 BOM。有 `NOT OK` 就改好再跑一次。
- 它认不出真名和聊天内容。外面的仓库 `git add` 之后，`git diff --cached` 要自己看一遍，尤其是说明里的例子和截图。

然后提交外面的仓库，提交说明一样用英文。推送前再跑一次 `check-repo.sh`，把刚才的提交也查进去。

## 5. 推送

三个仓库都是公开的，推出去就收不回来，所以每次都要用户明确同意，上一次的同意不算。

```bash
git -C OpenMU -c push.negotiate=true push fork main
git -C MuMainSrc -c push.negotiate=true push fork main     # 客户端也改了才需要
git -c push.negotiate=true push origin main
```

顺序是先 fork，后这个仓库，这样别人看到补丁时代码已经在了。

推完看一次 GitHub 的自动检查：`gh run list -R <用户名>/OpenMU -L 1`，大约要 20 分钟，不用守着。
红了就用 `gh run view <编号> -R <用户名>/OpenMU --log-failed` 找出是哪个测试，每个失败都要查。

## 汇报

说清楚四件事：测试过了多少个、补丁核对过没有、提交了没有、推送了没有。没做的直接说没做。
