<p align="center">
  <img src="TomatoClock/Resources/app-icon-source.png" width="108" alt="TomatoClock App Icon" />
</p>

<h1 align="center">番茄钟 · TomatoClock for macOS</h1>

<p align="center">
  一款原生、轻量、完全离线的 macOS 菜单栏番茄钟。<br/>
  纯 SwiftUI + AppKit 编写，零第三方依赖，安装包仅约 2.5 MB，无需 Xcode 即可 10 秒编译安装。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?style=flat-square&logo=apple" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5" />
  <img src="https://img.shields.io/badge/Dependencies-0-0F6F55?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-2438AD?style=flat-square" alt="MIT License" />
</p>

---

## 为什么做这个番茄钟？

市面上的 Mac 番茄钟要么是上百 MB 的 Electron 套壳、要么要开订阅会员、要么把统计和设置拆成一堆浮窗，最麻烦的是：专注到点时只在角落弹一条小通知，写代码或写文档一入神根本看不见，一抬头又多坐了一小时。

这个项目从自己每天重度使用的真实痛点出发，用纯原生 SwiftUI + AppKit 从零打磨：

- **常驻菜单栏，不占 Dock**：空闲时显示 `🍅 25:00`，专注时实时倒计时，休息时切换为咖啡杯，空闲不跑后台定时器、不额外耗电。
- **单面板一体化**：计时、任务清单、7 天统计、所有设置都在菜单栏下拉面板内切换，不另弹窗口；支持右上角 `📌` 钉住面板。
- **到点全屏毛玻璃提醒（不锁屏）**：专注结束时，所有显示器同步覆盖原生系统毛玻璃休息卡片，带实时大号倒计时与进度条；不锁屏，点一下或按任意键即回到桌面，并带 **0.8 秒防误触保护**（正打字不会被瞬间按掉）。
- **休息完无缝续接**：全屏提醒在休息走完后自动平滑切换为「回来继续」卡片，点击珊瑚红 **`▶ 继续专注`** 按钮直接开启下一轮；点空白处或按任意键只停铃收起，不会莫名其妙走起下一个 25 分钟。
- **任务清单 + 完工时间预估**：回车新增任务、悬停 `▶` 直接开始专注、双击改名、拖拽排序、右键设置预计番茄数，清单底部自动连同短/长休息一起推算 **「还要 N 个番茄 · 约 HH:mm 做完」**。
- **本地数据统计，完全离线**：内置 Swift Charts 近 7 天上午/下午堆叠柱状图、今日任务番茄占比、今日屏幕亮屏时长；纯本地 JSON 原子写入，不联网、无账号、无遥测。

---

## 界面预览

### 主面板（浅色 / 深色自适应）与统计页

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/panel-running-light.png" alt="浅色模式主面板" width="280" /><br/>
      <sub>浅色模式 · 计时与任务清单</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/panel-running-dark.png" alt="深色模式主面板" width="280" /><br/>
      <sub>深色模式 · 跟随系统外观</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/panel-stats-light.png" alt="番茄统计页" width="280" /><br/>
      <sub>面板内切换 · 近 7 天与任务分布</sub>
    </td>
  </tr>
</table>

### 到点全屏毛玻璃提醒（多屏覆盖 · 不锁屏 · 0.8 秒防误触）

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/fullscreen-focus-done.png" alt="专注完成休息倒计时全屏提醒" width="440" /><br/>
      <sub>专注完成 · 全屏毛玻璃与实时休息倒计时（实机为原生实时桌面虚化）</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/fullscreen-break-done.png" alt="休息结束回来继续全屏提醒" width="440" /><br/>
      <sub>休息结束 · 点「继续专注」直接开下一轮，点空白处或按键停下</sub>
    </td>
  </tr>
</table>

<details>
<summary>查看更多界面截图（休息态 / 设置页）</summary>
<br/>
<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/panel-break-light.png" alt="短休息面板" width="280" /><br/>
      <sub>短休息状态（叶子绿进度环）</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/panel-settings-light.png" alt="设置页" width="280" /><br/>
      <sub>面板内设置页（时长 / 自动开始 / 全屏提醒与预览 / 开机自启）</sub>
    </td>
  </tr>
</table>
</details>

---

## 安装方式

### 方式一：直接下载安装包（推荐）

1. 前往本仓库右侧 [Releases](../../releases) 页面，下载最新版的 `TomatoClock-v2.0.0-macOS-arm64.zip`。
2. 解压后把 `番茄钟.app` 拖进 `/Applications`（应用程序）文件夹。
3. 由于开源项目未购买苹果开发者签名，首次打开若系统提示「无法验证开发者」或「已损坏」，在终端执行一行移除隔离标记即可正常打开：

```bash
xattr -cr /Applications/番茄钟.app
```

### 方式二：源码一键编译安装（无需 Xcode）

只需要 macOS 13.0+ 和系统自带的命令行工具（如未安装，先执行 `xcode-select --install`）：

```bash
git clone https://github.com/taoye147/TomatoClock.git
cd TomatoClock
./build.sh install
```

约 10 秒即可完成原生编译、签名并自动安装启动到 `/Applications/番茄钟.app`（支持 Apple Silicon 与 Intel 芯片自动识别）。

其他构建命令：

```bash
./build.sh           # 仅编译到 build/番茄钟.app
./build.sh release   # 打包发布用 .zip 与 .sha256 到 dist/
```

---

## 容易被忽略但很省心的细节

| 场景 | 本项目的处理方式 |
| --- | --- |
| **计时精准不漂移** | 按目标结束时间戳计算剩余秒数，避免节能降频或拖动菜单导致 25 分钟越走越慢 |
| **合盖睡眠处理** | 监听系统睡眠与唤醒事件，合盖自动暂停，开盖自动接着走 |
| **跨天长休息重置** | 长休息进度按自然日零点清零，昨天的番茄不会误触发今天第一个长休息 |
| **通知中心不堆满** | 到点提醒始终只保留最新一条通知，响铃最多 5 分钟自动静音；点击历史旧通知不会打断当前计时 |
| **数据安全留底** | 数据保存在 `~/Library/Application Support/TomatoClock/`（`stats.json` / `tasks.json`），原子写入；若文件损坏自动改名备份留底，绝不直接清空覆盖 |
| **进程优雅退出** | 收到 `SIGTERM` 信号会先将当前亮屏时长安全落盘再退出 |

---

## 本地测试与离屏截图

仓库内置 **51 项自动化自检**（覆盖计时、合盖暂停、跨天清零、旧通知过滤、全屏提醒 0.8s 防误触、按钮坐标命中分流、任务持久化等全部核心链路），使用独立临时目录静音运行，不碰真实数据：

```bash
# 编译并运行 51 项自动化自检（300 倍速，约 5 秒跑完）
./build.sh
TOMATO_DATA_DIR=/tmp/tomato-selftest TOMATO_TIME_SCALE=300 build/番茄钟.app/Contents/MacOS/TomatoClock --selftest

# 导出全套浅色 / 深色 / 全屏提醒离屏截图
TOMATO_DATA_DIR=/tmp/tomato-shots-data build/番茄钟.app/Contents/MacOS/TomatoClock --snapshot /tmp/tomato-shots
```

---

## 项目结构

仅 18 个 Swift 源文件，无任何外部依赖库，非常适合阅读或二次魔改：

```text
TomatoClock/
├── Info.plist
├── Resources/
│   ├── app-icon-source.png
│   └── Assets.xcassets/
└── Sources/
    ├── TomatoClockApp.swift        # App 入口
    ├── AppDelegate.swift           # 菜单栏图标与倒计时、右键菜单、Popover 生命周期
    ├── PomodoroModel.swift         # 计时状态机、睡眠暂停、按天计轮、完工预估
    ├── FullScreenAlert.swift       # 多屏毛玻璃全屏提醒、休息倒计时、继续专注按钮命中分流
    ├── AlarmService.swift          # 铃声与单条可清理系统通知
    ├── PanelView.swift             # 主面板（顶栏、进度环、模式切换、当前任务）
    ├── TaskViews.swift             # 任务清单（增删改、拖拽排序、预计番茄、完工推算）
    ├── StatsView.swift             # 统计页（Swift Charts 7 天柱状图、任务占比、亮屏时长）
    ├── SettingsView.swift          # 面板内设置页与全屏预览入口
    ├── TaskStore.swift             # 任务持久化
    ├── StatsStore.swift            # 番茄与亮屏记录持久化
    ├── ScreenActivityTracker.swift # 屏幕亮屏时长追踪
    ├── AppSettings.swift           # UserDefaults 配置与开机自启（SMAppService）
    ├── Storage.swift               # 路径解析与防损坏备份
    ├── Theme.swift                 # 番茄红 / 叶子绿 / 天蓝主题与通用组件
    ├── TomatoIconView.swift        # 矢量绘制番茄图标
    ├── SelfTest.swift              # 51 项自动化回归测试
    └── SnapshotRenderer.swift      # 离屏高清截图渲染器
```

---

## 后续路线图（欢迎 PR）

- [ ] 全局快捷键（开始 / 暂停 / 呼出面板）
- [ ] URL Scheme（`tomatoclock://` 联动 Raycast / 快捷指令）
- [ ] 导出 CSV / Markdown 专注周报
- [ ] 自定义提示音与更多休息提示文案
- [ ] 英文界面多语言支持

---

## English Summary

**TomatoClock** is a lightweight (~2.5 MB), zero-dependency, offline-first native macOS menu bar Pomodoro timer built with pure SwiftUI & AppKit (macOS 13.0+).

- **Always-visible menu bar countdown** with zero idle timer polling and automatic sleep/wake pause.
- **All-in-one popover** combining timer, drag-to-reorder task list with finish-time estimation, 7-day Swift Charts analytics, and settings without spawning extra windows.
- **Multi-screen frosted-glass break overlay** with live break countdown, 0.8s anti-accidental-dismiss guard, and a dedicated "Continue Focus" button after break ends.
- **10-second build without Xcode**: just run `./build.sh install` with Xcode Command Line Tools.

---

## License

[MIT License](LICENSE) — 自由使用、修改与分发。如果这个小工具对你有帮助，欢迎点一颗 ⭐ Star！
