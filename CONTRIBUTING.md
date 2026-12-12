# 参与贡献

欢迎提交 Issue、建议和 Pull Request。

## 本地开发环境

不需要安装完整的 Xcode，只要有 macOS 13.0+ 和 Xcode Command Line Tools 即可：

```bash
xcode-select --install
./build.sh
```

## 修改后必跑自检

每次提交代码前，请先跑一遍内置的 51 项自动化自检（全程使用独立临时数据目录，不碰真实记录，不弹窗、静音运行）：

```bash
TOMATO_DATA_DIR=/tmp/tomato-selftest TOMATO_TIME_SCALE=300 build/番茄钟.app/Contents/MacOS/TomatoClock --selftest
```

如果改了界面布局，也可以一键导出全套浅色 / 深色 / 全屏提醒离屏截图肉眼验收：

```bash
TOMATO_DATA_DIR=/tmp/tomato-shots-data build/番茄钟.app/Contents/MacOS/TomatoClock --snapshot /tmp/tomato-shots
```

## 编码约定

- 保持零第三方依赖，仅使用 macOS 原生框架（AppKit / SwiftUI / Charts / UserNotifications / ServiceManagement）。
- 所有数据本地存储，不引入任何遥测或联网请求。
- 涉及计时或全屏交互的改动，请在 `SelfTest.swift` 中补充对应回归用例。
