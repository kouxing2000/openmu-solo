---
name: invite-friend
description: 帮用户邀请朋友联机玩这个奇迹 MU：查这台电脑在虚拟局域网里的地址、打开联机、建账号、写一份能直接交给朋友的 AI 助手去照做的邀请。只要用户说“邀请朋友”“让朋友加入”“和朋友一起玩”“怎么联机”“虚拟局域网”“Tailscale”“ZeroTier”，或者说“朋友连不上”“地址变了”“不想让别人进来了”，就用它，哪怕用户没有提到邀请文件。
---

# 邀请朋友联机

最后给用户的是一个文件 `邀请-账号名.md`。朋友把它交给自己的 AI 助手，那边就能装好客户端、连进来，不需要这个仓库的其他说明。

用户的电脑当服务器，朋友只装客户端。两台电脑靠虚拟局域网连在一起，不用在路由器上开端口：这个服务端没有为互联网做过防护。

## 要用户自己做的事

装软件、登录、输入密码和点防火墙的提示，都让用户自己来，你只说清楚点哪里。密码不要问，也不要写进邀请或对话。
下面每一步开始前，先看它是不是已经做好了，做好的就跳过。

## 1. 看现在的情况

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File .claude/skills/test-in-game/scripts/status.ps1
powershell -NoProfile -Command "Test-Path server/friends-can-join; Get-NetIPAddress -AddressFamily IPv4 -AddressState Preferred | Select-Object InterfaceAlias,IPAddress"
```

- `True`：联机已经打开。
- 有 `Tailscale` 或 `ZeroTier` 开头的网卡：虚拟局域网已经连着。
- 有人在游戏里：打开联机要重启服务端，先请用户退出游戏。

## 2. 虚拟局域网

先问朋友是不是和用户连着同一个 Wi-Fi 或路由器。是的话跳过这一步。

不在一起，推荐 Tailscale：个人免费，可以只分享这一台电脑，朋友看不到用户的其他设备。用户已经在用 ZeroTier 就继续用它，脚本两种都认得。

1. 告诉用户要装什么，同意以后运行 `winget install --id Tailscale.Tailscale -e`。Windows 会问要不要允许，由用户点。
2. 请用户打开 Tailscale，自己登录。
3. 再看一次网卡，要有 `Tailscale`，地址是 `100.` 开头。

## 3. 打开联机

它会问要不要换掉测试账号的密码，所以请用户在自己的终端里运行，不要替他运行：

```powershell
powershell -ExecutionPolicy Bypass -File friends.ps1 on
```

提醒他两件事：

- 自带的测试账号和用户自己的 `player`，密码都和账号名一样，里面有 GM 账号，能改所有人的角色，所以要换掉。
- 服务端启动时，防火墙如果问 `.NET Host`，点「允许」，「专用」和「公用」两个都勾上：不少家里的 Wi-Fi 在 Windows 里是「公用」。

## 4. 给朋友建账号

请用户双击「奇迹 - 管理后台」，在“游戏账号”那一页点最下面的“创建”，状态留着普通（`Normal`），安全码可以空着。登录名 3 到 10 个字母或数字，密码 3 到 10 个。密码由用户自己定，自己告诉朋友。不要把用户自己的 `player` 给朋友，两个人不能同时用一个账号。

## 5. 写邀请

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File friends.ps1 invite -Account 账号名
```

脚本会检查联机开了没有、账号对不对、朋友能不能从 GitHub 下载到一样的商店和物品，再按网络的种类写好步骤。它停下来时会说原因：

| 它说 | 怎么办 |
|---|---|
| 比 GitHub 上的新 | 这台电脑改过商店或物品，还没有推送。先照 before-commit 检查，用户同意以后推送。直接发出去的话，朋友看到的商人和价格是错的 |
| 是 GM 账号 | 给朋友另建一个普通账号 |
| 局域网的地址 | 朋友不在一起的话，回到第 2 步 |

地址不对就加上 `-Address`。写好以后自己读一遍，再把文件给用户看。文件里有用户的地址和账号名，不会提交进仓库，也不要替用户发出去。

## 6. 分享这台电脑

- **Tailscale：** 用户打开 https://login.tailscale.com/admin/machines ，在这台电脑那一行的菜单里选 Share，复制链接。链接和密码一样，只发给这一个朋友，30 天内有效。
- **ZeroTier：** 朋友加入以后，用户到 https://my.zerotier.com 的网络里给他的电脑打勾。
- **同一个局域网：** 不用做。

最后告诉用户，要发给朋友的一共是三样：邀请文件、分享链接、密码。密码和文件分开发。

## 朋友连不上

从近到远查，先在这台电脑上看，再请朋友看：

1. `status.ps1` 里服务端是 `ready`，`server/friends-can-join` 存在。
2. `Test-NetConnection 邀请里的地址 -Port 44406` 是 `True`。不是的话，服务端只监听了本机，或者地址变了。
3. 朋友那边同样的命令是 `False`，这边是 `True`：是防火墙或虚拟局域网。请用户在「允许应用通过防火墙」里看 `.NET Host`，再看两边的虚拟局域网是不是都连着。
4. 朋友能选服务器，选完就断：游戏还要用 45901、45902 和 45980 端口，看防火墙是不是只放行了一个。

地址变了，就运行 `friends.ps1 on` 和第 5 步，把新的邀请发过去，不用重装。

## 不想让别人进来了

`friends.ps1 off` 关掉全部人。只想请走一个，就在管理后台把他的账号改成封禁，再到 Tailscale 或 ZeroTier 的网页上取消分享。
