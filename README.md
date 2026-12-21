<div align="center">

<img src="Resources/icon-1024.png" width="128" alt="岁时">

# 岁时

**为中国人设计的 Mac 菜单栏万年历**

周一开头 · 农历节气 · 法定假日「休」「班」 · 纪念日 · 每日记录 · 工作日计算

[![Release](https://img.shields.io/github/v/release/Panmax/suishi?color=B9442F&label=%E6%9C%80%E6%96%B0%E7%89%88)](https://github.com/Panmax/suishi/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Panmax/suishi/total?color=3E7560&label=%E4%B8%8B%E8%BD%BD)](https://github.com/Panmax/suishi/releases)
[![Stars](https://img.shields.io/github/stars/Panmax/suishi?color=D49A3A&label=Stars)](https://github.com/Panmax/suishi/stargazers)
[![CI](https://img.shields.io/github/actions/workflow/status/Panmax/suishi/ci.yml?branch=main&label=CI)](https://github.com/Panmax/suishi/actions/workflows/ci.yml)
[![Holidays](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FPanmax%2Fsuishi%2Fmain%2Fdata%2Fholidays.json&query=%24.coverage&label=%E6%B3%95%E5%AE%9A%E5%81%87%E6%97%A5%E5%B7%B2%E6%94%B6%E5%BD%95%E8%87%B3&suffix=%20%E5%B9%B4&color=B9442F)](data/holidays.json)
<br>
[![macOS](https://img.shields.io/badge/macOS-14%2B-22201C?logo=apple&logoColor=white)](#安装)
[![Swift](https://img.shields.io/badge/SwiftUI-native-F05138?logo=swift&logoColor=white)](Sources)
[![Universal](https://img.shields.io/badge/Apple%20%E8%8A%AF%E7%89%87%20%2B%20Intel-universal-3E5C76)](#安装)
[![License](https://img.shields.io/github/license/Panmax/suishi?color=7B4F72&label=%E8%AE%B8%E5%8F%AF)](LICENSE)

<img src="docs/hero.png" width="900" alt="岁时截图">

</div>

---

## 为什么做岁时

macOS 自带的日历缺农历、缺节气、缺调休，周日开头；网页万年历塞进菜单栏又不能做标记、写记录。岁时只做一件事：**让你点一下菜单栏，就看清今天、这个月和下一个假期**，顺手记一笔。

> 颜色只表达一件事：**红色 = 不用上班**。周末和法定假日是红的；调休上班的周末会变回黑色，并盖一个小小的「班」字。

## 功能

<table>
<tr>
<td width="50%" valign="top">

### 📅 一眼看懂的月历
- 周一开头，按需显示 4 至 6 行，翻月时总高度保持不变
- 农历、二十四节气、传统节日、公历节日
- 法定假日 **休**、调休 **班**，整块着色
- 初一显示月份名（冬月、腊月、闰六月…）
- 可选 ISO 周数、洋节开关、南北方小年

</td>
<td width="50%" valign="top">

### 🔎 每一天的细节
- 农历全称、月大 / 月小、干支、生肖、星座
- 距下一节气、距下一个假期还有几天
- 正在放假时显示「还剩几天」
- 数九、三伏第几天
- 黄历宜忌、冲煞、星宿（可关闭）

</td>
</tr>
<tr>
<td valign="top">

### ✍️ 记录与标记
- 每天一段记录，自动保存。文字和待办可以混排。点「待办」添加一项，选中多行后再点可批量转换。
- 点圆圈勾选或恢复。行末回车续写，空待办回车退出。记录中的颜色标记与添加纪念日收在「…」里。
- 清单沿用原有 JSON 文本。行首的 `- [ ] `、`- [x] `、`- [X] `（含末尾空格）会显示为待办。旧版可读写这些文字，旧版提醒仍按原文处理。iCloud 继续按天合并，同时改同一天时较新的修改优先。
- [纪念日](#纪念日)支持公历和农历，可按周、月、年重复
- [备忘当天提醒](#备忘当天提醒)，可单独关闭某一天
- 朱砂 / 藤黄 / 竹青 / 黛蓝 / 紫檀 五色标记
- 「全部记录」按即将到来 / 过去分组，可搜索
- **iCloud 云盘同步**：多台 Mac 共用记录，按天合并
- JSON 导入导出

</td>
<td valign="top">

### ⌨️ 顺手
- 跳转页：年份面板、输入日期、**点节日 / 节气直接跳转**
- 全局快捷键 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>C</kbd> 随时呼出
- <kbd>⇧</kbd>+点击另一天：间隔天数 + 工作日（含调休）
- 键盘翻月 / 翻年 / 移动日期
- 6 套主题 × 浅色 / 深色，面板大小可拖动调整
- 登录时自动打开
- 自动更新：后台下载，面板收起时安装，签名校验
- 原生 SwiftUI，默认只在菜单栏显示，可选择同时在程序坞显示。空闲时 CPU 0%、内存约 60 MB

</td>
</tr>
</table>

## 主题

六套配色，每套都有浅色 / 深色，在 设置 → 主题 里一键切换：**宣纸**（默认）· **青瓷** · **黛蓝** · **樱粉** · **墨白** · **系统**（跟随 macOS 强调色）。

<img src="docs/themes.png" alt="六套主题" width="900">

面板大小可以拖动右下角自由调整，也可以在设置里选「紧凑 / 标准 / 宽大」。

## 截图

| 春节调休 | 间隔与工作日 | 每日记录与待办 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/spring-festival.png" width="260"> | <img src="docs/screenshots/range.png" width="260"> | <img src="docs/screenshots/note.png" width="260"> |
| **全部记录** | **闰月与三伏** | **周数 · 深色** |
| <img src="docs/screenshots/notes.png" width="260"> | <img src="docs/screenshots/leap.png" width="260"> | <img src="docs/screenshots/weekno-dark.png" width="260"> |
| **跳转：月份 · 节日 · 节气** | **跳转：年份面板** | **设置** |
| <img src="docs/screenshots/picker.png" width="260"> | <img src="docs/screenshots/years.png" width="260"> | <img src="docs/screenshots/settings.png" width="260"> |

## 安装

**下载**：到 [Releases](https://github.com/Panmax/suishi/releases/latest) 下载 `Suishi-x.y.z.dmg`，打开后把「岁时」拖到「应用程序」。

<img src="docs/dmg.png" width="560" alt="DMG 安装引导">

> 岁时尚未使用 Apple Developer ID 签名，也未经过 Apple 公证。如提示无法验证开发者，请先确认下载来源和文件完整性，再参阅 [Apple 的安全打开指南](https://support.apple.com/zh-cn/102445)。发布页提供 SHA-256 校验值。

**从源码构建**（只需 Command Line Tools，不需要 Xcode）：

```bash
git clone https://github.com/Panmax/suishi.git && cd suishi
./install.sh          # 构建 → 安装到 ~/Applications → 启动
./scripts/make-dmg.sh # 打包带安装引导页的 DMG
```

> 找不到菜单栏图标时，可按 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>C</kbd> 打开日历，也可以用聚焦搜索打开「岁时」。在「设置 → 打开岁时」里选择「仅图标」节省空间，或开启「同时在程序坞显示」。图标可见时，可以按住 <kbd>⌘</kbd> 将它拖到菜单栏右侧。

## 快捷键

| 按键 | 作用 | 按键 | 作用 |
| --- | --- | --- | --- |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>C</kbd> | 呼出 / 收起（全局） | <kbd>T</kbd> | 回到今天 |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>L</kbd> | 切换文字与待办 | <kbd>⌘</kbd><kbd>Z</kbd> | 撤销上一步编辑 |
| <kbd>←</kbd> <kbd>→</kbd> | 上 / 下个月 | <kbd>⏎</kbd> | 写记录 |
| <kbd>⇧</kbd><kbd>←</kbd> <kbd>⇧</kbd><kbd>→</kbd> | 上 / 下一年 | <kbd>esc</kbd> | 退出编辑 → 关闭浮层 → 收起 |
| <kbd>⌥</kbd><kbd>←</kbd> <kbd>⌥</kbd><kbd>→</kbd> | 前 / 后一天 | <kbd>⇧</kbd>+点击 | 计算间隔 |
| <kbd>↑</kbd> <kbd>↓</kbd> | 前 / 后一周 | <kbd>⌘</kbd><kbd>,</kbd> | 设置 |

右键菜单栏图标可以打开设置或退出。

面板收起不足 30 秒时，重新打开可以接着操作。满 30 秒后，普通打开会回到今天的日历。未保存的草稿和保存失败的内容会保留。点击通知会打开对应日期，正在编辑时会等你处理完草稿。

## 新一年的放假安排怎么来？

国务院一般在每年 **11 月** 发布次年的放假安排。岁时不需要你升级 App：

```mermaid
flowchart LR
    A["国务院办公厅<br/>节假日安排通知"] -->|当天| B["holiday-cn<br/>自动整理"]
    B -->|每天 09:17<br/>GitHub Action| C["data/holidays.json<br/>校验 + 19 项测试"]
    C -->|jsDelivr CDN<br/>GitHub 兜底| D["岁时.app<br/>每天检查一次"]
    D --> E["本机缓存<br/>离线可用"]
```

- 内置数据覆盖 2001–2027 年，离线也能用；在线数据到了就自动替换对应年份
- 同步任务会先跑完整测试，放假天数异常、日期不合法都会拒绝发布
- 设置页可以看到「已收录至 20XX 年」，也能手动「立即检查」
- 发现数据不对？[提一个日期数据 issue](https://github.com/Panmax/suishi/issues/new?template=data_error.yml)

## 纪念日

选中日期，点记录旁的「…」再选「为这天添加纪念日」，也可以打开面板底部的「纪念日」新建。填好名称即可保存。点日期可以修改年月日并核对公农历换算，点「重复」可以设置间隔。默认每年重复，不提醒。月历上的空心圆代表纪念日，实心点代表记录。

- **农历生日**　选择「生日」和「农历」，填入出生年月日，可选显示周岁。切换历法时保留同一天，保存前可核对接下来最多三次对应的公历日期。
- **重复**　支持一次、每 1 至 99 周、每 1 至 99 个月或每 1 至 99 年。按农历月重复时，闰月也算一个月。日期范围为公历 1901 到 2099 年。
- **遇到缺日或闰月**　没有这一天时默认用月末，也可跳过这次。闰月生日在没有对应闰月的年份，默认过同名普通月，也可跳过该年。之后仍按原始日期计算。
- **本机提醒**　可选当天、提前一天、提前一周。与备忘共用提醒时间，默认当地上午 9 点，开关相互独立。通知隐藏纪念日名称，点开定位到纪念日当天。与目标日期、提醒时间都相同的备忘合并，备忘正文是否显示仍按本机预览设置处理。
- **修改与删除**　编辑和删除作用于整条规则，保留各天的记录。

### 导入纪念日

1. 在原来的 Mac 上打开岁时，点「纪念日」→「导出」，保存 JSON 备份，例如「岁时纪念日-2026-12-21.json」。已有备份可直接进行下一步。
2. 在目标 Mac 上点「纪念日」→「导入」，选择这份文件。这里只接受岁时导出的纪念日备份，不支持直接导入日历（.ics）、表格或普通记录备份。
3. 导入会保留本机纪念日。同一纪念日的相同版本会跳过，不同版本会分别保留。已删除的纪念日也可以从备份恢复。提醒设置不会随文件导入，需要时请在这台 Mac 上设置。

普通记录请在「设置」→「导入记录」中导入。备份中同一天的记录会替换本机那天的备忘、待办和颜色标记，建议先导出一份本机记录。

## 备忘当天提醒

在「设置」打开「备忘当天提醒」，允许 macOS 发送通知。首次把文字写到未来日期并保存后，也可以点记录旁的「开启提醒」进入设置。默认关闭。

- 开启后，已有和新写的未来文字记录都在当天上午 9 点提醒，时间可调。当天新写的随手记、过去的记录和纯颜色标记不提醒。
- 点记录旁的铃铛可以只关闭这一天，再点一次恢复。改写会更新待发通知，清空文字会取消提醒。点通知直接回到对应日期。
- 已完成的待办、空待办不提醒。当天仍有普通文字或未完成事项时，继续按原有时间提醒。
- 默认只显示日期。选择「原文首行」后，跳过已完成的待办和空行，首个有效行的前 26 个字符可能出现在锁屏、共享屏幕和通知中心。
- 开关、时间、预览和单日静音只在本机生效，不随 iCloud 或导出文件同步。两台 Mac 都开启时，两台都可能收到提醒。
- 备忘与纪念日共用最近 60 条提醒的名额。每条按年重复的纪念日最多预排 3 次，按月或周重复的最多预排 12 次，岁时运行时陆续补入。专注模式、休眠和系统通知设置可能影响显示。岁时不会额外补发过期提醒。

## iCloud 同步

在 设置 → **同步到 iCloud 云盘** 打开即可，不需要登录任何账号。

- 记录存放在「iCloud 云盘 / 岁时 / notes.json」，由系统在你的多台 Mac 间同步
- 纪念日同步到同一目录的 `anniversaries.json`。两台 Mac 离线改了同一条纪念日时，两份修改都会保留，方便核对。旧版仍可单独读写备忘
- **按天合并**：两台 Mac 改了不同的日子都会保留；同一天两边都改，较新的修改优先；删除也会同步
- 本机始终保留一份副本（`~/Library/Application Support/Suishi/`），断网照常使用，联网后自动合并
- 合并逻辑有专门的自测：`Suishi --selftest-sync` 模拟三台 Mac 共用一个云盘目录，CI 每次都会跑

> 为什么不用 CloudKit？CloudKit 需要 Apple 开发者账号签名。iCloud 云盘文件同步不需要开发者账号，从源码构建的版本也能用。

## 隐私

- 记录只存在你自己的设备和你自己的 iCloud 云盘里
- 只有两类网络请求：下载公开的 `holidays.json`，以及每天检查一次 GitHub 上的新版本（[Sparkle](https://sparkle-project.org)，不上报系统信息，可在设置中关闭）。都不带任何个人信息，没有统计、没有账号

## 开发

```bash
./build.sh                          # 构建 build/岁时.app
ARCHS="arm64 x86_64" ./build.sh     # universal
node --test Tests/*.test.mjs        # 农历 / 节气 / 假期 / 工作日测试
"build/岁时.app/Contents/MacOS/Suishi" --selftest-sync   # iCloud 合并自测
bash Tests/run-reminders.sh          # 使用模拟通知中心，不申请系统权限
./snapshots.sh                      # 离屏渲染全部截图（不读写你的真实数据）
```

项目结构和约定见 [CONTRIBUTING.md](CONTRIBUTING.md)。界面是 SwiftUI + AppKit；日历规则写在 [`Resources/shim.js`](Resources/shim.js)，通过 JavaScriptCore 运行，和测试用的是同一份代码。

## 📊 项目数据

| 农历范围 | 节气 | 节日规则 | 法定假日数据 | 自动化测试 |
| :---: | :---: | :---: | :---: | :---: |
| **1901 – 2099** | **24** | **29** | ![](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FPanmax%2Fsuishi%2Fmain%2Fdata%2Fholidays.json&query=%24.coverage&label=%E8%87%B3&suffix=%20%E5%B9%B4&color=B9442F) | [日历、同步、备忘提醒](.github/workflows/ci.yml) |

<div align="center">

![提交活跃度](https://img.shields.io/github/commit-activity/m/Panmax/suishi?label=%E6%9C%AC%E6%9C%88%E6%8F%90%E4%BA%A4&color=3E5C76)
![最近提交](https://img.shields.io/github/last-commit/Panmax/suishi?label=%E6%9C%80%E8%BF%91%E6%9B%B4%E6%96%B0&color=5E8C6A)
![Issues](https://img.shields.io/github/issues/Panmax/suishi?label=Issues&color=D49A3A)
![最新版下载](https://img.shields.io/github/downloads/Panmax/suishi/latest/total?label=%E6%9C%80%E6%96%B0%E7%89%88%E4%B8%8B%E8%BD%BD&color=3E7560)
![代码体积](https://img.shields.io/github/languages/code-size/Panmax/suishi?label=%E4%BB%A3%E7%A0%81%E4%BD%93%E7%A7%AF&color=7B4F72)

<a href="https://star-history.com/#Panmax/suishi&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=Panmax/suishi&type=Date&theme=dark">
    <img alt="Star History" src="https://api.star-history.com/svg?repos=Panmax/suishi&type=Date" width="640">
  </picture>
</a>

<a href="https://github.com/Panmax/suishi/graphs/contributors"><img src="https://contrib.rocks/image?repo=Panmax/suishi" alt="贡献者"></a>

</div>

## 致谢

- [6tail/lunar-javascript](https://github.com/6tail/lunar-javascript)（MIT）：农历、节气、干支、黄历算法
- [NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn)（MIT）：从国务院通知自动整理的节假日数据

## 许可

[MIT](LICENSE) © 2026 Panmax
