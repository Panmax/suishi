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
./snapshots.sh                # 离屏渲染截图到 docs/screenshots（不会动你的真实数据）
```

## 代码结构

| 路径 | 说明 |
| --- | --- |
| `Sources/main.swift` | 菜单栏图标、弹出面板、全局快捷键、键盘与滚轮 |
| `Sources/Views.swift` | SwiftUI 界面 |
| `Sources/Model.swift` | 状态、设置、记录存储与 iCloud 云盘同步、节假日在线同步 |
| `Sources/Engine.swift` | 通过 JavaScriptCore 调用日历逻辑 |
| `Sources/Snapshot.swift` | 离屏截图（自测 / 文档） |
| `Sources/SyncSelfTest.swift` | iCloud 合并自测：`Suishi --selftest-sync` |
| `Resources/shim.js` | 岁时自己的日历规则：节日优先级、假期倒计时、工作日计算… |
| `Resources/lunar.min.js` | [lunar-javascript](https://github.com/6tail/lunar-javascript)（MIT） |
| `data/holidays.json` | 在线下发的法定节假日数据，由 Action 每日同步 |

## 约定

- 日历规则改动放在 `shim.js`，并在 `Tests/calendar.test.mjs` 补测试
- 界面改动请附浅色 / 深色截图
- 提交信息用中文或英文均可，一句话说清改了什么
