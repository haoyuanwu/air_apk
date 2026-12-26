# AirAPK · 安卓无线安装助手

AirAPK 是一款面向 Windows 和 macOS 的桌面工具，能通过 Wi-Fi 给支持无线调试的 Android 手机、平板和手表安装 APK。选中设备，拖入安装包，核对包名和版本后即可安装。整个过程无需数据线，也不用手动输入 ADB 命令。

![AirAPK 主界面，已选中一块 Android 手表，并载入待安装的 APK](docs/airapk.png)

*界面预览使用示例设备、网络地址和安装包。*

## 主要功能

- **发现与连接**　通过 mDNS 搜索局域网内的调试设备，支持六位码配对，也可以手动输入 IP 和端口。
- **查看设备信息**　显示型号、Android 版本、API 级别、电量、可用存储和 CPU 架构。在「详情」中还可以查看厂商和屏幕分辨率。
- **检查安装包**　在本地读取 APK 的包名、版本和大小。如果能读取到应用的最低系统要求和设备 API 级别，会在安装前检查兼容性。
- **指定安装目标**　多台设备在线时可以切换目标。安装前会再次检查目标是否在线、文件是否变化，避免误装到其他设备。
- **排查安装失败**　常见的签名冲突、版本过低、架构不匹配和空间不足会显示中文提示。点击底部「操作记录」可查看 ADB 返回的详情。

## 开始使用

### 1. 准备电脑和设备

从源码运行请先看[本地构建](#本地构建)。如果已有 Windows 程序包，请完整解压后打开 `AirAPK.exe`，保留同目录的 DLL 和 `data` 文件夹。

AirAPK 调用电脑上的 ADB，仓库不附带 ADB。右上角显示「ADB 就绪」即可继续。若未检测到，请下载并解压 [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools)，点击右上角齿轮，选择 Windows 的 `adb.exe` 或 macOS 的 `adb`。

让电脑和设备接入同一可信 Wi-Fi，在 Android 的「开发者选项」中开启「无线调试」。如果系统询问局域网权限，请允许访问。

### 2. 首次配对

已经配对过的设备可以直接跳到下一步。

1. 在设备的「无线调试」页面点开「使用配对码配对设备」，保持弹窗打开。
2. 在 AirAPK 中点击「重新搜索」，找到相同地址的设备并点击「配对」。也可以点击「配对设备」，手动填写弹窗中的 IP 和配对端口。
3. 输入六位配对码。配对成功后，AirAPK 会尝试查找连接端口并连接。

| 要做的事 | 在设备上查看的位置 | 要填的信息 |
| --- | --- | --- |
| 首次配对 | 「使用配对码配对设备」弹窗 | IP、配对端口、六位配对码 |
| 日常连接 | 「无线调试」主页 | IP、连接端口 |

**配对端口和连接端口通常不同。** 如果配对成功但没有连上，请返回无线调试主页查看当前连接端口。

### 3. 连接并安装

1. 在「搜索局域网」中选择设备并连接，或在「手动输入」中粘贴 `IP:端口`。如果列表里已有该 IP，输入 IP 即可自动填入已发现的端口。
2. 核对设备名称和地址。将 APK 拖进窗口中的文件区域，或点击「选择文件」。
3. 点击「安装到设备」，核对目标和安装包信息后确认。部分设备还需要在设备屏幕上授权。
4. 查看底部的安装结果。使用完毕后可点击「断开」，并按需关闭设备的无线调试。

### 4. 使用命令控制台

点击右上角的终端图标可显示或隐藏控制台。默认选中「本机」，Windows 使用 `cmd.exe`，macOS 使用 `/bin/sh`。连接设备后，切换到「设备 Shell」，核对工具栏中的设备地址，再输入 `getprop ro.product.model` 等 Android 命令，无需加 `adb shell` 前缀。

每次执行都会新建一个进程。需要复用的变量请写在同一条命令里。设备断开或更换时，控制台会暂停设备命令，重新选中「设备 Shell」后即可继续。本机与各设备的命令历史分开保存，关闭控制台后清空。

## 常见问题

**搜不到设备怎么办？**

搜索依赖设备通过 mDNS 广播的 IPv4 调试服务。访客网络隔离、VPN 或多播限制可能影响搜索。可以直接填写无线调试主页的地址。切换网络或重开无线调试后，端口可能会变化。

**可以更新已有应用吗？**

可以。AirAPK 使用 `adb -s <设备> install -r <文件>` 尝试覆盖更新。签名不匹配或版本过低时，请选择正确的安装包。工具不会为了绕过错误而自动卸载应用或清除数据。

**支持哪些安装包？**

目前支持完整的单文件 `.apk`。不支持 XAPK、APKS、AAB 或需要多个分包一起安装的应用。请只安装来源可信的文件，最终兼容性和签名由 Android 系统判断。

**配对码和操作记录存在哪里？**

配对码通过标准输入传给 ADB，AirAPK 不保存配对码。配对凭据由 ADB 和设备管理。最近 80 条操作记录保存在内存中。手动选择的 ADB 路径保存在用户主目录的 `.airapk/adb-path`。

更多配置方法见 [Android 官方无线调试指南](https://developer.android.com/tools/adb#connect-to-a-device-over-wi-fi)。

## 本地构建

本项目使用 Flutter 3.47.7 和 Dart 3.13.5 开发。Windows 版已完成构建、启动和实机信息读取验证。macOS 工程及构建脚本已提供，尚未在 Mac 上验证。

```sh
git clone https://github.com/haoyuanwu/air_apk.git
cd air_apk
flutter pub get
```

| 平台 | 开发环境 | 调试运行 | 构建发布版 |
| --- | --- | --- | --- |
| Windows | Visual Studio，安装「使用 C++ 的桌面开发」工作负载 | `flutter run -d windows` | `flutter build windows --release` |
| macOS | Xcode 和 Flutter macOS 桌面开发环境 | `flutter run -d macos` | `bash tool/build-macos.sh` |

- Windows x64 构建产物位于 `build/windows/x64/runner/Release/`。
- macOS 脚本会生成 `AirAPK.app` 和 `dist/AirAPK-macOS.zip`。为调用外部 ADB，macOS 工程关闭了 App Sandbox。脚本不包含面向公开分发的签名和公证流程。

### 检查与测试

```sh
flutter analyze
flutter test
```

自动化测试使用模拟 ADB，覆盖设备发现、配对、目标选择、离线处理、安装确认和窗口布局，不会向实机安装应用。

- `dart run tool/check_adb.dart` 读取已授权设备的信息和局域网发现结果。
- `dart run tool/check_apk.dart <APK路径>` 在本地检查安装包元数据。
