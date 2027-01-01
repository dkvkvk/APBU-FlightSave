# 胡闹航班存档 Mod · APBU FlightSave

**昨天 6 个人飞到第 9 天，今天换了一个人，还能接着玩吗？** 可以。房主在原电脑上读档，新队友跟着团队从第 9 天继续，个人统计从零开始。老队友下次回来，匹配成功后还能接上自己的记录。

《ALL PASSENGERS BUCKLE UP Demo》非官方联机存档模组。**只有房主需要安装**，队友用原版加入。主菜单和局内设置里就能操作，支持 6 个手动档和 4 个滚动自动档。

Host-only co-op saves for changing crews. [English guide](README.en.md) · [中文说明](TJMultiplayerSave/使用说明.md) · [换人实测](#离线验证记录)

[下载房主安装包 1.3.0](https://github.com/dkvkvk/APBU-FlightSave/releases/download/v1.3.0/APBU-FlightSave-1.3.0-Win64.zip) · [查看新手长图](https://github.com/dkvkvk/APBU-FlightSave/releases/download/v1.3.0/APBU-FlightSave-1.3.0-Guide.png) · [版本说明与校验值](https://github.com/dkvkvk/APBU-FlightSave/releases/tag/v1.3.0)

适用 Windows 10 / 11 64 位，Steam Demo **Build 27809580**（游戏内 `1.0.0-69052845`）。界面为简体中文。安装包包含 UE4SS 4.0.0 必要组件。其他构建及正式版尚未验证，版本不符时安装器会停止。

![游戏内的航班存档窗口，可以选择六个手动槽位，查看当天进度和上次机组](截图/存档面板.png)

如果这份存档帮你们续上了一局，欢迎点右上角 **Star** 收藏。遇到问题可以[反馈](https://github.com/dkvkvk/APBU-FlightSave/issues/new)，请附游戏版本和操作步骤，记得遮住昵称和账号信息。

## 第一次用

1. **安装**　退出游戏，解压上面的房主安装包，双击「航班存档安装器」。看到[已找到游戏](Installer/Art/安装.png)后核对目录，点「安装航班存档」。看到[安装完成](Installer/Art/安装完成.png)后从 Steam 启动游戏。首次看到「欢迎登机！」时先点「进入主菜单」。
2. **保存**　自己开房或选「单人机长」。回到航站楼，先别开登机口，让队员放下手里的设备。按 Esc → 设置 → 航班存档，选「空槽位」并点「保存本局」。看到绿色的保存提示后再退出。
3. **继续**　在主菜单点「航班存档」，选好进度，点「预约读档」和「确认预约」。点右上角「返回」，自己创建航班或选「单人机长」。进航站楼后自动恢复。

如果要分享给其他房主，发送上面的 ZIP 和 PNG 即可。GitHub 的源码压缩包用于开发。安装器没有代码签名，遇到系统拦截请停下核对文件来源，保留系统防护。

## 从哪里打开

- [主菜单首页](截图/主菜单.png)的入口在「单人机长」上方。如果游戏显示[「重返上次航班」](截图/主菜单有重返航班.png)，存档按钮会再向上让出一行。
- 局内按 Esc，在[暂停菜单](截图/暂停页.png)点「设置」，再点[设置页底部](截图/局内设置.png)的「航班存档」。它位于「重置此页」和「返回」之间。
- F8 也只在这两处开关窗口。[开场动画](截图/开场.png)、首页的设置页、查找航班和正常游玩时不会弹出入口。
- 在[预约读档](截图/预约读档.png)窗口选好进度，再选「单人机长」或自己创建航班。保存时请回到航站楼，保持登机口关闭。

[完整使用说明](TJMultiplayerSave/使用说明.md) · [存档窗口实拍](截图/存档面板.png)

## 换队友后会怎样

仍然是房主加至多五名队员。离队的人不占位置。房主保管整队进度，队员有各自的服务、维修和跌倒统计。可识别账号时优先使用账号，否则使用唯一昵称。同名且无法区分时不会按座位顺序分配。沿用别人的昵称或改名有误认、漏认的可能。

如需换一支队伍并清空个人记录，读档确认时选「仅恢复团队进度」，然后保存到新槽位。这样原档仍能供原班人马继续。

## 离线验证记录

2027 年 1 月 1 日完成。测试数据与正式存档分开。下表中的字母是测试昵称，H 是房主。

| 测试 | 当前机组 | 验证结果 |
| --- | --- | --- |
| 六人存档 | H A B C D E | 每名队员有独立的统计 |
| 有人缺席，新人加入，队伍顺序改变 | H E F C B A | F 三项为 0，D 的记录仍保存在本条进度里 |
| 旧队员回归 | H F D A B E | D 恢复为 41、42、43，F 仍为 0 |
| 房主先加载，之后再加入 | H B D C E F | 老队员匹配各自统计，F 仍为 0 |
| C 断线，房主五人时存档，C 重新加入 | H A B C D F | C 恢复为 31、32、33，回到六人 |

五轮均使用本机六个游戏进程和 127.0.0.1 私有连接。只在房主启用存档模组，队员进程带测试记录器。每轮六端都核对了第 9 天、现金 6850、配额 2750 / 5200、剩余 1 班、机体 78.5%、燃油 85%、14 件设备和当轮个人统计。没有使用六个 Steam 账号联网，账号匹配另用模拟标识测试。

正式安装路径完成正常开场与跳过开场两次离线启动，加载 1.3.0 和 FlightMenu.dll，退出码均为 0。同版本的隔离副本用于 Steam 全屏首页、局内界面和实际按钮交互测试。在离线副本中模拟了「重返上次航班」条件，核对了游戏原生按钮的实际位置。测试过 800×600、1280×720、1707×1067 画面及局内 125% 界面大小。保留的截图使用离线环境和测试昵称。

使用已安装脚本运行 Lua 5.4、5.5 测试，各通过 134 项，包括 77 项存读档、19 项菜单、19 项空闲行为和 19 项 JSON。模拟测试不需要 Steam，也不操作正式存档。

## 卸载与存档备份

- 安装器安装的版本，退出游戏后再次打开同一个安装器，点「卸载模组」。已保存的进度会保留。检测到不兼容的组件或本地文件被改动时，安装器会停止操作。
- 手动备份时先退出游戏，再复制整个 `%LOCALAPPDATA%\TrashJet\Saved\SaveMod\slots` 文件夹。实际存档可能含队员昵称和账号信息，请勿将其提交到仓库。
- [模组目录](TJMultiplayerSave)含脚本和预编译的菜单组件。[菜单识别组件](Native/FlightMenu.c)读取游戏当前页面和按钮位置。版本不匹配时，入口会隐藏。
- [离线测试](Tests)使用模拟接口和匿名样例。[安装器](Installer)包含构建脚本、[图解排版程序](Installer/Manual.cs)和[插图来源](Installer/Art/插图说明.md)。

## 复测和编译

在此目录使用 Python 3.12 和 Lupa 2.9。运行下列命令，换成 `--lua 55` 可以再测 Lua 5.5。

```powershell
$src = '.\TJMultiplayerSave\Scripts'
python3.12 -B Tests\run_qa.py "$src\main.lua" --lua 54 --fixture Tests\fixtures\sample-v1.json
python3.12 -B Tests\run_qa.py "$src\main.lua" --lua 54 --window
python3.12 -B Tests\run_qa.py "$src\main.lua" --lua 54 --inspector
python3.12 -B Tests\run_qa.py "$src\json.lua" --lua 54 --json
```

已带编译好的组件。源码使用 Zig 0.13.0 的 C 编译器，以下命令将复编结果放入临时目录。

```powershell
zig cc -target x86_64-windows-gnu -std=c11 -Os -fno-strict-aliasing -Wall -Wextra -shared -s -o "$env:TEMP\FlightMenu.dll" Native\FlightMenu.c
```

## 分享包复测与构建

在独立的中文 Steam 库副本中，安装器通过了 27 项测试。测试覆盖全新安装、重复安装、保留已有模组和存档、版本不符时停止、兼容的 UE4SS 复用及卸载。最终 ZIP 经解压并在空白游戏副本中调用安装逻辑，实测游戏离线正常加载 1.3.0 和菜单组件，入口位于「单人机长」上方。首次启动需先通过欢迎页。另用演示进度验证了空槽位保存、确认预约和进入航站楼恢复设备。上述测试均在本机进行。

[构建脚本](Installer/Build.ps1)使用 PowerShell 7 和 Windows 自带的 .NET Framework 4.x 编译器。使用 [UE4SS 4.0.0 发布文件](https://github.com/UE4SS-RE/RE-UE4SS/releases/expanded_assets/v4.0.0)中的 `UE4SS_v4.0.0.zip`，脚本会核对官方文件摘要并保留[许可](https://github.com/UE4SS-RE/RE-UE4SS/blob/main/LICENSE)。分享包仅在打包时为菜单脚本加入[中文路径兼容处理](Installer/WindowsPath.lua)，源码目录保持原样。

```powershell
.\Installer\Build.ps1 -UE4SSArchive 'E:\Downloads\UE4SS_v4.0.0.zip' -WithTests
```

在项目目录下运行，示例中的下载路径按实际情况填写。输出在 `.share-qa` 下，长图和分步图位于其中的 `manual` 文件夹。编译不会修改游戏或覆盖已发布的分享包。测试程序仅适用于隔离的游戏副本。

## 参考项目

在游戏内构建窗口和处理输入时参考了 [TJ20Plus](https://github.com/k694631546-sketch/all-passengers-buckle-up-20-player-mod) 和 [UE4SS ModMenu](https://github.com/arvidson/ue4ss-ModMenu)。还对照了 [APBU-FlightLog](https://github.com/0110wabisabi/APBU-FlightLog) 和 [TrashJetSaveMod](https://github.com/wiesiek1221/TrashJetSaveMod) 的存档思路。模组保留原版人数上限。[来源和许可](TJMultiplayerSave/NOTICE.txt)
