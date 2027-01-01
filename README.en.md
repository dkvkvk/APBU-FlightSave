# APBU FlightSave · ALL PASSENGERS BUCKLE UP Demo

[中文说明](README.md) · [Windows installer](https://github.com/dkvkvk/APBU-FlightSave/releases/download/v1.3.0/APBU-FlightSave-1.3.0-Win64.zip) · [Illustrated guide in Chinese](https://github.com/dkvkvk/APBU-FlightSave/releases/download/v1.3.0/APBU-FlightSave-1.3.0-Guide.png) · [Checksums](https://github.com/dkvkvk/APBU-FlightSave/releases/tag/v1.3.0)

**One of your six players is away and someone new wants to join?** Keep the same host and continue your run with a different crew. New players start with zero personal stats. Returning players can recover their own service, repair and fall counts when matched.

Only the host installs this unofficial mod. Friends can join with the unmodified game. It adds a save window to the main menu and the in-game settings page, with six manual slots and four rolling autosaves.

**Supported build** — Steam Demo 27809580 (in-game version `1.0.0-69052845`), 64-bit Windows 10 or 11. The installer and in-game controls are in Simplified Chinese. The full game and other demo builds are unverified.

![Save panel with six slots and a six-person crew on day nine](截图/存档面板.png)

## First run

1. Close the game. Extract the Win64 ZIP and open **航班存档安装器**. Check the game directory and click **安装航班存档** (Install). The installer includes the required UE4SS 4.0.0 components. It is unsigned. If your system blocks it, stop and verify the source.
2. Launch the demo through Steam. On the welcome screen, choose **进入主菜单** (Main menu). Start a new flight as the host or choose solo.
3. At the terminal, before opening the boarding gate, have everyone put down their equipment. Press **Esc** → **设置** (Settings) → **航班存档** (Flight saves). Pick **空槽位** (Empty slot), then **保存本局** (Save run). Wait for the green confirmation. **覆盖保存** means overwrite.
4. Next time, on the same host computer, open **航班存档** on the main menu. Pick the slot → **预约读档** (Queue load) → **确认预约** (Confirm) → **返回** (Back). Choose **创建航班** (Host) or **单人机长** (Solo). Progress returns once you reach the terminal. Joining another host cancels the queued load.

[Main menu](截图/主菜单.png) · [Pause menu](截图/暂停页.png) · [In-game settings](截图/局内设置.png) · [Queue a load](截图/预约读档.png)

## What happens when the crew changes?

- The original six-player limit applies, including the host. Missing players do not take a seat. Keep saving from the same run with the default matching option to retain absent players' recorded stats.
- The host inherits the host record. Crew members are matched by account when possible, otherwise by unique nickname. A reused or changed name can cause a mismatch if no stable account ID is available. Ambiguous names are never assigned by seat order.
- **仅恢复团队进度** (Team progress only) clears personal stats and crew history for that branch. Use an empty slot to keep the old branch.
- Saves live on the host computer in `%LOCALAPPDATA%\TrashJet\Saved\SaveMod\slots`. Close the game before backing up the whole folder. Save files can contain player names and identifiers. Keep them private.
- To uninstall a copy installed with this package, exit the game, reopen the installer and choose **卸载模组**. Existing saves are retained.

## What was tested?

Five local six-process runs covered a replacement player, a returning teammate, changed join order, late joins and reconnection. The runs used loopback networking with test names. Account matching was separately tested with simulated identifiers. Six separate live Steam accounts were not tested. [Test details and build instructions](README.md#离线验证记录)

If FlightSave helped your crew keep a run going, a **Star** is appreciated. [Report a problem](https://github.com/dkvkvk/APBU-FlightSave/issues/new) with the demo build and steps to reproduce. Please remove names and account IDs from screenshots.

[Credits and third-party notices](TJMultiplayerSave/NOTICE.txt)
