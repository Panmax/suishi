# 参与贡献

感谢你愿意让岁时变得更好！

## 开发环境

- macOS 14+，安装 Xcode 或 Command Line Tools（`xcode-select --install`），无需 Xcode 工程
- Node.js 18+（仅用于运行日历逻辑测试和同步脚本）

```bash
./build.sh                    # 构建到 build/岁时.app
./install.sh                  # 构建并安装到 ~/Applications，然后启动
ARCHS="arm64 x86_64" ./build.sh   # universal 版本
node --test Tests/*.test.mjs  # 农历 / 节气 / 假期测试
./scripts/run-isolated.sh "build/岁时.app" --selftest-sync
bash Tests/run-reminders.sh    # 隔离的本机提醒测试，不会发送通知
./snapshots.sh                # 离屏渲染截图到 docs/screenshots（不会动你的真实数据）
```

请用上述脚本运行自测和截图。macOS 可能在查询登录项状态时把路径更新为当前副本。脚本会在临时目录中为测试副本设置独立的应用标识，避免影响正式安装版。单张截图可用 `./scripts/run-isolated.sh "build/岁时.app" --snapshot smoke.png`。

## 代码结构

| 路径 | 说明 |
| --- | --- |
| `Sources/main.swift` | 菜单栏图标、弹出面板、全局快捷键、键盘 |
| `Sources/Views.swift` | SwiftUI 界面 |
| `Sources/Model.swift` | 状态、设置、记录存储与 iCloud 云盘同步、节假日在线同步 |
| `Sources/Reminders.swift`、`Sources/ReminderViews.swift` | 设备本地提醒、系统队列核对与设置 |
| `Sources/Updater.swift` | 自动更新（[Sparkle](https://sparkle-project.org) 2，由 `build.sh` 下载固定版本并校验） |
| `Sources/Engine.swift` | 通过 JavaScriptCore 调用日历逻辑 |
| `Sources/Snapshot.swift` | 离屏截图（自测 / 文档） |
| `Sources/SyncSelfTest.swift` | iCloud 合并自测（通过 run-isolated.sh 运行） |
| `Resources/shim.js` | 岁时自己的日历规则：节日优先级、假期倒计时、工作日计算… |
| `Resources/lunar.min.js` | [lunar-javascript](https://github.com/6tail/lunar-javascript)（MIT） |
| `data/holidays.json` | 在线下发的法定节假日数据，由 Action 每日同步 |

## 发布

1. 在 `CHANGELOG.md` 写好 `## x.y.z — 日期` 一节，同步修改 `Info.plist` 的版本号
2. 推送 `vx.y.z` 标签。Release 工作流会构建 universal 版本，打出 DMG / zip，用 Sparkle 私钥给 zip 和 `appcast.xml` 签名，并一起上传到 Release
3. App 从 `releases/latest/download/appcast.xml` 读取更新，所以新 Release 发布后，已安装的岁时就会收到
4. 同步 Homebrew Tap（[`Panmax/homebrew-tap`](https://github.com/Panmax/homebrew-tap)）：本机执行 `./scripts/update-homebrew-tap.sh` 可立即把 `Casks/suishi.rb` 更新到最新版本号与 DMG SHA-256；Tap 仓库自身的定时任务也会自动对齐最新 Release

签名私钥在仓库 Secret `SPARKLE_ED_PRIVATE_KEY`（维护者钥匙串里也有一份，账户名 `suishi`），公钥写在 `Info.plist` 的 `SUPublicEDKey`。私钥一旦丢失，已安装的版本就无法再自动更新，请妥善备份。

## 约定

- 日历规则改动放在 `shim.js`，并在 `Tests/calendar.test.mjs` 补测试
- 界面改动请附浅色 / 深色截图
- 提交信息用中文或英文均可，一句话说清改了什么
