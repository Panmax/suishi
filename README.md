<div align="center">

<img src="Resources/icon-1024.png" width="84" alt="岁时应用图标">

# 岁时

**Mac 菜单栏里的万年历**

查农历和调休，记下家人的生日，把当天要做的事一件件勾掉。

[**下载最新版**](https://github.com/Panmax/suishi/releases/latest)　·　[截图](#截图)　·　[安装指南](#安装)　·　[产品官网](https://suishi.jiapan.me)　·　[更新日志](CHANGELOG.md)

[![最新版本](https://img.shields.io/github/v/release/Panmax/suishi?color=B9442F&label=%E6%9C%80%E6%96%B0%E7%89%88)](https://github.com/Panmax/suishi/releases/latest)
[![支持 macOS 14 及以上](https://img.shields.io/badge/macOS-14%2B-22201C?logo=apple&logoColor=white)](#安装)
[![Apple 芯片和 Intel](https://img.shields.io/badge/Apple%20%E8%8A%AF%E7%89%87%20%2B%20Intel-universal-3E5C76)](#安装)
[![持续集成](https://img.shields.io/github/actions/workflow/status/Panmax/suishi/ci.yml?branch=main&label=CI)](https://github.com/Panmax/suishi/actions/workflows/ci.yml)
[![开源许可](https://img.shields.io/github/license/Panmax/suishi?color=7B4F72)](LICENSE)

<img src="docs/hero.png" width="900" alt="岁时浅色和深色月历。冬至前一天的记录里，晚饭时间已经确认，还有三件待办">

</div>

## 功能

点一下菜单栏里的日历图标打开岁时，再点一下收起。也可以在任何应用里按 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>C</kbd>。收起不到 30 秒，重开可以接着操作。满 30 秒后再打开就回到今天。未保存的纪念日草稿和保存失败的记录会保留。

| 想做什么 | 怎么做 |
| --- | --- |
| [查放假和调休](#月历与工作日) | 「休」表示放假，「班」表示调休上班。选中一天，按住 ⇧ 点另一天，可以跨月计算工作日。 |
| [把备忘变成清单](#每日记录与待办) | 选中一行或多行，点「待办」。做完点圆圈，再点一次就能恢复。 |
| [记农历生日](#纪念日) | 在「纪念日」里选「生日」和「农历」，保存前就能核对接下来三次的公历日期。 |
| [到那天提醒我](#备忘当天提醒) | 在设置里开启「备忘当天提醒」。纪念日还可以提前一天或一周提醒。 |
| [看星座运势](#星座运势) | 在「设置」→「外观与日历」→「星座运势」里选好星座，日期详情会多一行「运势」，点开看全文。 |
| [换一台 Mac](#icloud-同步) | 开启 iCloud 云盘同步，或分别[导入纪念日](#导入纪念日)和普通记录。每台 Mac 独立设置提醒。 |

## 截图

以下界面来自[岁时 v1.6.1](https://github.com/Panmax/suishi/releases/tag/v1.6.1)，使用示例数据。点击图片可查看大图。

### 月历与工作日

每周从周一开始。月历按月份显示四至六行，翻月时总高度不变。记录框固定在面板底部，最小尺寸也看得见，上面的内容放不下时可以滚动。点一天可以查农历、干支、生肖、星座、数九和三伏，也能看到离下个节气和假期还有几天，鼠标停在那一行上会显示具体日期。

**算工作日时，首尾两天都算。** 例如下图从 2026 年 12 月 28 日到 2027 年 1 月 29 日，相隔 32 天，含首尾共 33 天，其中 24 个工作日。已公布的调休会计入，缺少放假数据的年份按普通周末计算。

| 春节假期与调休 | 跨月计算工作日 | 闰月与三伏 |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/spring-festival.png" width="262" alt="2027 年春节放假九天，上班的周末标有班字">](docs/screenshots/spring-festival.png) | [<img src="docs/screenshots/range.png" width="262" alt="跨年选择两天，区间共 33 天，其中工作日 24 天">](docs/screenshots/range.png) | [<img src="docs/screenshots/leap.png" width="262" alt="2025 年 7 月 30 日是闰六月初六，正值中伏">](docs/screenshots/leap.png) |

### 每日记录与待办

选一天按 <kbd>⏎</kbd> 写记录，内容自动保存。文字和待办可以穿插着写，记录上方会显示完成进度。

- **写清单**　点「待办」添加一项，或选中多行按 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>L</kbd> 批量转换。在行末按回车继续下一项，在空待办上按回车回到普通文字。
- **跨日顺延**　查看今天时，若过去 7 天内还有未完成的待办，记录上方会提示未完项数。点开可在原日期直接勾掉，或单条、全部移到今天。
- **标记和查找**　点记录旁的「…」给这天加上颜色标记，或添加纪念日。标记有五种颜色。月历上的实心点代表记录或颜色标记，空心圆代表纪念日。点「全部记录」可以搜索过去和即将到来的记录。
- **撤销**　点错了可以再次点圆圈，或直接按 <kbd>⌘</kbd><kbd>Z</kbd> 撤销。

| 文字和待办混排 | 深色模式与周数 | 搜索全部记录 |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/note.png" width="262" alt="冬至前一天，四项待办中已完成一项">](docs/screenshots/note.png) | [<img src="docs/screenshots/weekno-dark.png" width="262" alt="深色月历左侧显示周数，两项待办均已勾选">](docs/screenshots/weekno-dark.png) | [<img src="docs/screenshots/notes.png" width="262" alt="全部记录按即将到来和过去分组，保留待办勾选状态">](docs/screenshots/notes.png) |

### 纪念日

点底部「纪念日」→[「新建纪念日」](docs/screenshots/anniversary-new.png)，或选中日期，点记录旁的「…」→「为这天添加纪念日」。默认每年重复，提醒默认关闭。

妈妈的生日是农历八月初六，明年是哪一天？选「生日」和「农历」，填好出生日期，开启「显示周岁」就能核对未来三次生日的公历日期和年龄。在「本机提醒」里选「提前一天」，保存后把订座和取蛋糕写进生日当天的待办。

| 全部纪念日 | 农历生日 | 生日当天的安排 |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/anniversary-list.png" width="262" alt="妈妈生日和结婚纪念日按下一次日期排序">](docs/screenshots/anniversary-list.png) | [<img src="docs/screenshots/anniversary.png" width="262" alt="编辑农历八月初六的生日，显示未来三次公历日期和周岁">](docs/screenshots/anniversary.png) | [<img src="docs/screenshots/theme-xuan.png" width="262" alt="9 月 6 日的月历里，已订座，还要取蛋糕">](docs/screenshots/theme-xuan.png) |

- **重复**　可选不重复，也可按周、月或年重复，间隔可设为 1 到 99。按农历月重复时，闰月也算一个月。支持的公历日期范围是 1901 至 2099 年。
- **缺日和闰月**　当月没有指定日期时，默认用月末，也可以跳过这次。闰月生日遇到没有对应闰月的年份，默认过同名普通月，也可跳过该年。后续日期仍按原规则计算。
- **修改与删除**　作用于整条重复规则。删除纪念日会取消相应提醒，保留各天的记录。

### 跳转与设置

点月历左上角的年月，可以输入日期（如 `2027-2-5`）、直接点节日或节气，也可以再点年份，按十年一组选择。设置里可以显示 ISO 周数、黄历宜忌和洋节，选择南方或北方小年。

| 节日和节气 | 选择年份 | 打开方式与外观 |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/picker.png" width="262" alt="按月份、节日或节气跳转，也可以输入日期">](docs/screenshots/picker.png) | [<img src="docs/screenshots/years.png" width="262" alt="在 2020 至 2029 年之间选择年份">](docs/screenshots/years.png) | [<img src="docs/screenshots/settings.png" width="262" alt="可设置菜单栏图标、全局快捷键、程序坞入口、主题及尺寸">](docs/screenshots/settings.png) |

### 星座运势

默认不显示。在「设置」→「外观与日历」→「星座运势」里选好星座后，每天的详情里会多一行「运势」，点一下展开建议和感情、工作、财运三项评分。翻到别的日期，也能看那天的运势。

<img src="docs/screenshots/horoscope.png" width="262" alt="12 月 24 日水瓶座的运势，展开后显示一句建议和三项评分">

内容按当天正午月亮所在的星座，对应到你星座的宫位得出，鼠标停在展开的内容上可以看到依据。全部在本机推算，断网也能看。同一天的结果固定不变。仅供娱乐。

## 主题

在[「设置」→「外观与日历」](docs/screenshots/settings-themes.png)中可以选择宣纸、青瓷、黛蓝、樱粉、墨白或系统配色。每套都能跟随系统，或固定为浅色、深色。面板有紧凑、标准和[宽大](docs/screenshots/large.png)三种尺寸，也能拖动右下角调整。

<img src="docs/themes.png" width="900" alt="六套主题的浅色与深色对照。上排为宣纸、青瓷、黛蓝，下排为樱粉、墨白、系统">

## 安装

支持 **macOS 14 及以上**，Apple 芯片和 Intel Mac 使用同一个安装包。

1. 从 [GitHub Releases](https://github.com/Panmax/suishi/releases/latest) 下载 `Suishi-x.y.z.dmg`，打开后把「岁时」拖到「应用程序」；或者直接通过 **Homebrew Tap** 安装：

```bash
brew install --cask panmax/tap/suishi
```

2. 打开岁时，在菜单栏点日历图标。右键点图标可以打开设置或退出。
3. 找不到图标时，按 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>C</kbd> 或用聚焦搜索「岁时」。在「设置」→「打开岁时」里，可以选择「仅图标」节省空间，或开启「同时在程序坞显示」。图标可见时，按住 ⌘ 可将它拖到菜单栏右侧。

<img src="docs/dmg.png" width="560" alt="把安装窗口左侧的岁时拖到右侧的应用程序文件夹">

### 首次打开提示「未打开“岁时”」？

岁时是个人开源免费作品，暂未使用付费的 Apple Developer ID 签名。首次安装后只需按下面两步放行一次，**之后日常打开和应用内自动更新都不会再拦截**：

1. **第一步**：在弹出的「未打开“岁时”」窗口中点**「完成」**（不要点移到废纸篓）。
2. **第二步**：打开**「系统设置」→「隐私与安全性」**，滑到底部「安全性」区域点**「仍要打开」**，输入 Mac 登录密码或用触控 ID 确认即可（macOS 14 用户也可直接在「应用程序」中按住 Control 点岁时选「打开」）。

<img src="docs/gatekeeper.png" width="760" alt="首次打开岁时的两步放行指引：第一步在未打开岁时弹窗中点完成，第二步在系统设置隐私与安全性底部点仍要打开">

> 发布页提供每次安装包的 SHA-256 校验值；更多说明可参阅 [Apple 官方安全打开指南](https://support.apple.com/zh-cn/102445)。

已经安装过岁时？在「设置」中点「检查更新」即可。默认每天检查一次，后台下载，面板收起后安装。Sparkle 会验证更新源和更新包的签名。自动检查、自动安装和登录时自动打开都可以在设置里调整。要使用「登录时自动打开」，请从系统或个人的「应用程序」文件夹启动岁时。

## 备忘当天提醒

在「设置」→「同步与提醒」中开启「备忘当天提醒」，并允许 macOS 发送通知。提醒默认关闭，开启后默认在**当地时间上午 9 点**提醒，时间可调。

- **哪些会提醒**　提前写给未来某天的文字和未完成待办。点记录旁的铃铛可以单独关闭或恢复那一天的提醒。只剩已完成的待办、空待办或颜色标记时不提醒。当天才新建的备忘也不提醒。
- **通知里显示什么**　默认隐藏正文，点通知可打开对应日期。选择「原文首行」后，岁时会跳过空行和已完成的待办，最多显示首个有效行的 26 个字符。内容可能出现在锁屏或共享屏幕上。
- **纪念日怎么提醒**　在每条纪念日里选当天、提前一天或提前一周。它与备忘共用提醒时间，开关独立。通知隐藏纪念日名称。同一天的纪念日和备忘同时到期时，会合成一条通知。

<details>
<summary>多台 Mac 和大量提醒如何处理</summary>

每台 Mac 的提醒开关、时间、预览和单日静音都独立设置。两台都开启时，两台都可能收到通知。

备忘与纪念日共用最近 60 条通知的名额。每条按年重复的纪念日最多预排 3 次，按月或周重复的最多预排 12 次，岁时运行时会陆续补入。专注模式、屏幕共享或休眠可能影响显示，岁时不会额外补发错过的通知。

</details>

## 备份与导入

岁时把纪念日和普通记录分开备份。两种文件都是 JSON，**导入时对已有内容的处理不同**。

| 内容 | 导出和导入入口 | 导入后会怎样 |
| --- | --- | --- |
| 纪念日、生日和重复规则 | 「纪念日」里的「导出」和「导入」 | 保留本机纪念日。同一纪念日的相同版本自动跳过，不同版本分别保留。 |
| 备忘、待办及勾选状态、颜色标记 | 「设置」里的「导出记录」和「导入记录」 | 同一天本机已有不同内容时，可选择**按修改时间保留较新记录**或**用备份覆盖**，其他日期不变。 |

### 导入纪念日

1. 在原来的 Mac 上打开「纪念日」，点「导出」，保存类似 `岁时纪念日-2026-12-21.json` 的文件。已有备份可直接进行下一步。
2. 在目标 Mac 上打开「纪念日」，点[左下角的「导入」](docs/screenshots/anniversary-empty.png)，选择这份文件。这里只接受岁时导出的纪念日备份，不支持直接导入 `.ics`、表格或普通记录备份。
3. 回到列表核对结果。旧备份也可以恢复已删除的纪念日。提醒偏好不会随文件导入，需要时请在这台 Mac 上设置。

<img src="docs/screenshots/anniversary-import.png" width="735" alt="纪念日文件选择器会提示选择岁时导出的 JSON 备份，保留已有纪念日并跳过相同版本">

## iCloud 同步

在使用同一 Apple 账户的 Mac 上打开 iCloud 云盘，再分别开启「设置」→「同步到 iCloud 云盘」。无需注册岁时账号。

- 记录和待办保存在 `iCloud 云盘/岁时/notes.json`，按天合并。两台 Mac 改不同日期时都会保留，同时改同一天时以较新的修改为准。删除也会同步。
- 纪念日保存在同一目录的 `anniversaries.json`。两台 Mac 离线修改同一条纪念日时，两份修改都会保留，便于核对。
- 本机副本位于 `~/Library/Application Support/Suishi/`，断网也能使用。多台 Mac 一起用待办时，建议都升级到 1.6.0 或更高版本。旧版会把待办当成普通文字显示和提醒。

## 快捷键

方向键和 <kbd>T</kbd> 在月历上生效。编辑文字时，方向键用于移动光标。全程可以不碰鼠标：<kbd>Tab</kbd> 逐项移动，空格按下，<kbd>←</kbd> <kbd>→</kbd> 切换分段选项，无需在系统设置里打开「键盘导航」。

| 按键 | 操作 | 按键 | 操作 |
| --- | --- | --- | --- |
| `⌃⌥C` | 全局打开或收起 | `T` | 回到今天 |
| `←` `→` | 前一天或后一天 | `↑` `↓` | 前一周或后一周 |
| `⌘←` `⌘→` | 上月或下月 | `⇧←` `⇧→` | 上年或下年 |
| `⏎` | 开始写记录 | `⇧` 点另一天 | 计算间隔和工作日 |
| `⇧⌘L` | 文字和待办互转 | `⌘Z` / `⇧⌘Z` | 撤销或重做 |
| `⇧⌘U` | 勾选或恢复光标所在的待办 | `⇧⌘T` | 跳到日期、节日或节气 |
| `⌘F` | 搜索全部记录 | `⌘N` | 为所选日期新建纪念日 |
| `⌘,` | 打开设置 | `⌘W` | 收起面板 |

按 `Esc` 可依次结束编辑、关闭当前页面或退出间隔计算，最后收起日历。

## 新一年的放假安排怎么来？

v1.9.0 内置 2001 至 2027 年的放假安排。新安排发布后，无需等岁时发新版。

1. [holiday-cn](https://github.com/NateScarlet/holiday-cn) 根据国务院办公厅通知整理数据。
2. [同步任务](.github/workflows/sync-holidays.yml) 每天定时检查，数据校验和自动化测试通过后才更新 [holidays.json](data/holidays.json)。
3. 岁时每天检查一次，优先从 jsDelivr 下载，失败时尝试 GitHub。数据缓存在本机，离线也能查。

可在「设置」→「法定节假日数据」查看收录年份或点「立即检查」。发现错误请[反馈具体日期](https://github.com/Panmax/suishi/issues/new?template=data_error.yml)。

## 隐私

记录和纪念日保存在本机。开启同步后，文件由你自己的 iCloud 云盘同步。岁时不收集使用统计，检查假期数据和应用更新时不会上传记录或纪念日。你选的星座只存在这台 Mac 上，运势也在本机推算。

## 开发

岁时使用 SwiftUI 和 AppKit 开发。构建只需 Xcode Command Line Tools，首次构建会下载并校验 Sparkle。日历规则位于 [shim.js](Resources/shim.js)，通过 JavaScriptCore 运行。

```bash
git clone https://github.com/Panmax/suishi.git
cd suishi
./build.sh
```

构建结果在 `build/岁时.app`。运行 `./install.sh` 会重新构建，安装到 `~/Applications` 并启动。制作通用安装包时，先构建两个架构，再生成 DMG。

```bash
ARCHS="arm64 x86_64" ./build.sh
./scripts/make-dmg.sh
```

<details>
<summary>测试、数据格式与截图</summary>

先执行 `./build.sh`，再按需运行以下命令。截图和同步自测使用独立的应用副本，避免影响已安装岁时的登录项。提醒测试使用模拟通知中心，不会申请通知权限。

```bash
node --test Tests/*.test.mjs
./scripts/run-isolated.sh "build/岁时.app" --selftest-sync
bash Tests/run-reminders.sh
```

- `./snapshots.sh` 用示例数据离屏渲染应用截图，不读取个人记录。
- `./scripts/make-marketing.sh --readme-only` 会重新生成应用截图、头图和主题图，不改动官网文件。需要 Node.js 和 Google Chrome。文件选择器截图单独取自使用样例备份的系统对话框，已裁去侧栏。

待办沿用原来的 JSON 文本格式，行首的 `- [ ] `、`- [x] `、`- [X] `（含末尾空格）会显示为待办。

</details>

更多开发和发布约定见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 项目数据

<div align="center">

[![累计下载](https://img.shields.io/github/downloads/Panmax/suishi/total?color=3E7560&label=%E4%B8%8B%E8%BD%BD)](https://github.com/Panmax/suishi/releases)
[![Stars](https://img.shields.io/github/stars/Panmax/suishi?color=D49A3A&label=Stars)](https://github.com/Panmax/suishi/stargazers)
[![假期数据收录年份](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FPanmax%2Fsuishi%2Fmain%2Fdata%2Fholidays.json&query=%24.coverage&label=%E5%81%87%E6%9C%9F%E6%94%B6%E5%BD%95%E8%87%B3&suffix=%20%E5%B9%B4&color=B9442F)](data/holidays.json)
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

- [6tail/lunar-javascript](https://github.com/6tail/lunar-javascript)（MIT）提供农历、节气、干支与黄历算法
- [NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn)（MIT）根据国务院通知整理节假日数据

## 许可

[MIT](LICENSE) © 2026 Panmax
