# 07 - JingPad C1 / JingOS 屏幕共享链路排查报告

- 整理日期：2026-12-01
- 执行设备：JingPad C1 / JingOS
- 执行用户：stephen
- 工作目录：~/portal-candidate/pipewire-dev-inspect
- 报告角色：员工2
- 当前状态：排查阶段；尚未完成真正的屏幕视频流捕获
- 关联交接文档：08-JingOS屏幕共享问题交接说明_20261201.md

---

## 1. 工作目标

本轮工作的目标是定位 JingOS 下桌面应用无法通过 XDG Desktop Portal 使用 ScreenCast 的原因，重点验证以下链路：

1. KWin Wayland 是否提供 KDE Screencast 协议。
2. KWin 是否允许应用访问该协议。
3. PipeWire 用户服务、运行库和 Core 是否正常。
4. KDE Portal Backend 是否实现 ScreenCast。
5. XDG Desktop Portal Frontend 是否向应用暴露标准 ScreenCast 接口。
6. 最终能否通过 Portal 创建捕获会话，并建立 PipeWire 视频流。

本轮以只读检查、独立解包和最小程序测试为主，没有直接升级或替换系统核心软件包。

## 2. 当前环境与关键版本

根据本轮终端输出及此前已确认的 JingOS 环境：

| 组件 | 版本 / 状态 |
|---|---|
| 设备系统 | JingOS，JingPad C1 |
| 系统基础 | Ubuntu 20.04 / Focal，ARM64 |
| 架构 | aarch64 |
| KWin | 5.20.5；软件包版本为 4:5.20.5+p20.04+git20220119.10337-0 |
| PipeWire 运行库 | libpipewire-0.3-0 0.3.20-0xneon+20.04+focal+build18 |
| XDG Desktop Portal Frontend | 1.8.0-2+20.04+focal+build6 |
| KDE Portal Backend | D-Bus 名称 org.freedesktop.impl.portal.desktop.kde；Backend 接口 version=1 |
| PipeWire 开发头文件 | 本地解包版本 0.3.33，未安装到系统 |
| Wayland 开发头文件 | 本地解包 libwayland-dev 1.18.0-1ubuntu0.1，未安装到系统 |
| Wayland Socket | wayland-1 |
| KWin 启动参数 | --xwayland --hwcomposer --socket=wayland-1 --libinput 等 |

注意：PipeWire 开发头文件 0.3.33 与系统运行库 0.3.20 不是同一版本。本轮只验证了最小 API 的编译和运行，不能据此认定所有 0.3.33 API 均与 0.3.20 ABI 兼容。

## 3. 已完成工作及测试结果

### 3.1 PipeWire 开发包检查与独立解包

从 KDE Neon Focal ARM64 软件包仓库下载：

- libpipewire-0.3-dev 0.3.33-0+20.04+focal+release+build42
- libspa-0.2-dev 0.3.33-0+20.04+focal+release+build42

使用 dpkg-deb -x 解包至：

~~~text
~/portal-candidate/pipewire-dev-inspect/local-root/
~~~

检查确认包含：

- /usr/include/pipewire-0.3/pipewire/
- /usr/include/spa-0.2/spa/
- libpipewire-0.3.pc
- libspa-0.2.pc

开发包的 Depends 指向同版本运行库，但本轮没有安装这些 DEB，也没有替换系统现有 0.3.20 运行库。

### 3.2 PipeWire 最小初始化测试

创建 pipewire-probe.c，调用：

- pw_init()
- pw_deinit()

编译时使用本地解包的 0.3.33 头文件，并显式链接系统当前的 libpipewire-0.3.so.0。

测试结果：

~~~text
ldd -r ./pipewire-probe
无未解析符号

./pipewire-probe
PIPEWIRE_PROBE_EXIT=0
~~~

结论：最小初始化/反初始化路径可运行。

### 3.3 PipeWire Core 连接测试

创建 pipewire-connect-probe.c，执行：

1. pw_init()
2. pw_main_loop_new()
3. pw_context_new()
4. pw_context_connect()
5. pw_core_disconnect()
6. 清理 context 和 main loop

测试结果：

~~~text
PASS: PipeWire Core connection established
EXIT=0
~~~

结论：当前用户会话中的 PipeWire Core 可被独立 C 程序连接。

限制：该测试没有创建视频 Stream，也没有验证 KWin 输出的捕获帧。

### 3.4 PipeWire 当前节点检查

执行：

~~~bash
pw-cli ls Node
~~~

本轮观察到：

~~~text
id 28, type PipeWire:Interface:Node/3
node.name = "Dummy-Driver"
~~~

当前只看到 Dummy-Driver。尚未通过 Portal 启动捕获，因此不能以此判断 Screencast 视频节点是否能够创建。

PipeWire 和 pipewire-media-session 进程存在。日志中还出现 RTKit ServiceUnknown、无法设置 realtime priority、BlueZ API 缺失等信息。这些是当前环境的调度/蓝牙相关警告，尚无证据证明它们就是 ScreenCast 接口缺失的直接原因。

### 3.5 Wayland Registry 独立枚举

系统没有安装 wayland-utils，apt-cache policy wayland-utils 无候选包，执行 apt-get install wayland-utils 也提示 Unable to locate package。

通过 apt-get download 下载 libwayland-dev 1.18.0-1ubuntu0.1 ARM64 包，独立解包到：

~~~text
~/portal-candidate/pipewire-dev-inspect/wayland-dev-local/root/
~~~

未将该开发包安装到系统。

编写 wayland-globals.c，使用 wl_display_connect、wl_display_get_registry、wl_registry_add_listener 和 wl_display_roundtrip 枚举 Wayland 全局接口。

编译成功，ldd -r 未发现未解析符号，程序能够连接 wayland-1 并完成 registry 枚举。

### 3.6 KWin Screencast 协议授权验证

第一次运行 Wayland Registry 枚举程序时，列表中没有：

~~~text
zkde_screencast_unstable_v1
~~~

检查发现系统中多个桌面文件声明了 X-KDE-Wayland-Interfaces，例如：

- /usr/share/applications/org.kde.plasmashell.desktop
- /usr/share/applications/org.freedesktop.impl.portal.desktop.kde.desktop
- /usr/share/applications/com.jingos.panel.desktop
- /usr/share/applications/com.jingos.homescreen.desktop

为单独验证 KWin 的应用授权机制，创建用户级测试桌面文件：

~~~text
~/.local/share/applications/kwin-screencast-probe.desktop
~~~

主要内容：

~~~ini
[Desktop Entry]
Type=Application
Name=KWin Screencast Registry Probe
Exec=/home/stephen/portal-candidate/pipewire-dev-inspect/wayland-globals
NoDisplay=true
Terminal=false
X-KDE-Wayland-Interfaces=zkde_screencast_unstable_v1
~~~

执行：

~~~bash
kbuildsycoca5 --noincremental
~~~

随后再次运行 wayland-globals，结果出现：

~~~text
GLOBAL id=35 interface=zkde_screencast_unstable_v1 version=1
PASS: Wayland registry enumeration completed
~~~

结论：KWin 的 Screencast 协议在测试应用获得 X-KDE-Wayland-Interfaces 授权后能够注册。此前看不到该接口，与应用授权机制有关。

注意：这证明的是协议可见性/授权，不等于已经完成屏幕捕获。

kbuildsycoca5 同时输出两条警告：com.jingos.panel.desktop 和 com.jingos.homescreen.desktop 的 Type=Application 文件位于 Shared Data 而不是 Applications，KDE 将其判定为 Invalid Service。该现象需要后续确认是否影响桌面应用身份或授权查找。

### 3.7 KWin 本体支持情况

KWin 进程：

~~~text
4264 /usr/bin/kwin_wayland
--xwayland --hwcomposer --socket=wayland-1 --libinput
--lockscreen --inputmethod maliit-keyboard
~~~

KWin 软件包版本：

~~~text
kwin-wayland 4:5.20.5+p20.04+git20220119.10337-0
~~~

执行 ldd /usr/bin/kwin_wayland，确认动态依赖包含：

~~~text
libpipewire-0.3.so.0
~~~

执行 strings /usr/bin/kwin_wayland，发现大量 Screencast/ PipeWire 实现符号和字符串，包括：

- ScreencastManagerFactory
- KWin::PipeWireCore
- KWin::PipeWireStream
- KWin::ScreencastManager
- Failed to create PipeWire context
- Failed to create PipeWire stream
- zkde_screencast_unstable_v1 相关接口符号

结论：当前 KWin 二进制包含 Screencast/PipeWire 实现，且动态链接 PipeWire 运行库。没有必要在未取得新证据前先替换 KWin。

### 3.8 KDE Portal Backend 检查

Backend 执行文件：

~~~text
/usr/lib/aarch64-linux-gnu/libexec/xdg-desktop-portal-kde
~~~

D-Bus 名称：

~~~text
org.freedesktop.impl.portal.desktop.kde
~~~

测试时 D-Bus 状态显示 PID 22113，进程实际执行上述 KDE Backend 二进制。

Backend 完整 introspect 中存在：

~~~text
org.freedesktop.impl.portal.ScreenCast
.CreateSession
.SelectSources
.Start
.AvailableCursorModes = 7
.AvailableSourceTypes = 1
.version = 1
~~~

AvailableSourceTypes=1 表示 Backend 声明支持 Monitor/显示器捕获能力。

因此，Backend 并非完全没有 ScreenCast 接口。它至少暴露了 CreateSession、SelectSources、Start 和相关能力属性。

OpenPipeWireRemote 不应被要求作为 KDE Backend 的独立方法；它属于公共 Portal Frontend 的 ScreenCast 接口流程。

### 3.9 XDG Portal Frontend 检查

Frontend 执行文件：

~~~text
/usr/libexec/xdg-desktop-portal
~~~

软件包版本：

~~~text
xdg-desktop-portal 1.8.0-2+20.04+focal+build6 arm64
~~~

完整 introspect：

~~~bash
busctl --user introspect --no-pager \
  org.freedesktop.portal.Desktop \
  /org/freedesktop/portal/desktop
~~~

结果中没有：

~~~text
org.freedesktop.portal.ScreenCast
~~~

进一步查询：

~~~bash
busctl --user get-property \
  org.freedesktop.portal.Desktop \
  /org/freedesktop/portal/desktop \
  org.freedesktop.portal.ScreenCast \
  AvailableSourceTypes
~~~

返回：

~~~text
No such interface “org.freedesktop.portal.ScreenCast”
~~~

这是本轮最明确的功能故障：公共 Portal Frontend 没有向应用暴露 ScreenCast 接口。

### 3.10 Frontend 二进制特征复核

对 /usr/libexec/xdg-desktop-portal 执行：

- ldd
- readelf -d
- strings

观察结果：

- ldd 没有显示 PipeWire/SPA 动态库依赖。
- readelf -d 没有显示 PipeWire/SPA NEEDED 项。
- strings 中却存在 ScreenCast 相关代码字符串，包括：
  - org.freedesktop.portal.ScreenCast
  - OpenPipeWireRemote
  - OpenPipewireRemote
  - handle-open-pipewire-remote
  - XdpScreenCast
  - XdpScreenCastProxy
  - XdpScreenCastSkeleton
  - org.freedesktop.impl.portal.ScreenCast
  - XdpImplScreenCast

重要判断：Frontend 不直接链接 libpipewire，不足以证明它没有编译 PipeWire/ScreenCast 支持。Portal Frontend 的职责是通过 D-Bus 与 Backend 协作并传递 PipeWire Remote FD；不能仅凭 ldd 结果判断编译功能缺失。

二进制字符串只能证明存在相关代码/类型字符串，不能证明运行时成功注册接口。

### 3.11 Portal 启动日志异常

执行：

~~~bash
journalctl --user -b -u xdg-desktop-portal --no-pager
~~~

日志在 2026-12-01 01:32:23 至 01:32:33 期间多次出现：

~~~text
Failed to create file chooser proxy:
Error calling StartServiceByName for
org.freedesktop.impl.portal.desktop.kde:
Process org.freedesktop.impl.portal.desktop.kde received signal 6

No skeleton to export
~~~

相同问题还出现在 app chooser、print、screenshot、notification、inhibit、access、account、email 等代理创建过程。

signal 6 对应 SIGABRT。该日志说明 KDE Backend 在一次 D-Bus 激活过程中曾异常中止，Frontend 因此无法创建多个 Backend 代理/Skeleton。

后续日志显示 Frontend 被重启，测试时 D-Bus 中已经存在新的 Frontend 和 Backend 进程。必须继续确认当前 Backend 是否仍会崩溃，以及 Frontend 是否成功选择和连接 KDE Backend。

日志中的 cgroup memory.limit_in_bytes、PR_SET_MM 等信息目前没有证据与 ScreenCast 故障直接相关，暂不作为根因。

## 4. 本轮结论

### 4.1 已经确认的事实

1. PipeWire 运行服务存在，独立程序可以初始化并连接 PipeWire Core。
2. KWin 5.20.5 二进制包含 Screencast/PipeWire 相关实现，并链接 PipeWire 运行库。
3. KWin Wayland Registry 在测试应用获得授权后可以注册 zkde_screencast_unstable_v1。
4. KDE Portal Backend 暴露 ScreenCast CreateSession、SelectSources、Start。
5. Backend AvailableSourceTypes=1，声明支持显示器捕获。
6. XDG Portal Frontend 当前没有导出 org.freedesktop.portal.ScreenCast。
7. Portal 历史日志记录了 KDE Backend 收到 SIGABRT，随后多个 Backend Proxy 创建失败并出现 No skeleton to export。

### 4.2 当前最可能的排查方向

优先检查 XDG Portal Frontend 与 KDE Backend 的注册、选择、D-Bus 激活和初始化过程。

重点方向：

- KDE Backend .portal 元数据文件是否存在且配置正确。
- D-Bus service 文件是否指向正确的 Backend 可执行文件。
- portals.conf / 桌面环境变量是否选择 KDE Backend。
- KDE Backend 是否因 Qt/KF/ABI 或运行环境问题发生 SIGABRT。
- Backend 当前进程虽然存在，但 Frontend 是否真正成功绑定其 ScreenCast 接口。
- Frontend 的 ScreenCast Skeleton 是否因 Backend 不可用而没有导出。

### 4.3 暂时不能下结论的事项

- 不能认定 xdg-desktop-portal 1.8.0 一定是没有编译 PipeWire 支持。
- 不能认定 PipeWire 0.3.20 与 0.3.33 的所有 API/ABI 都兼容。
- 不能认定 KWin 到 PipeWire 的实际视频流已经工作。
- 不能认定 ScreenCast 已经修复。
- 不能仅凭 Backend AvailableSourceTypes=1 认定 Start/FD/视频帧链路完整。

之前提出的“Focal Frontend 构建缺少 PipeWire 支持”只能保留为待证假设；当前二进制字符串及 Backend SIGABRT 日志提示应先调查 Backend 注册/启动链路。

## 5. 本轮文件和系统改动

### 5.1 工作目录新增/生成的文件

目录：

~~~text
~/portal-candidate/pipewire-dev-inspect/
~~~

主要文件：

- libpipewire-0.3-dev_0.3.33-..._arm64.deb
- libspa-0.2-dev_0.3.33-..._arm64.deb
- local-root/
- pipewire-probe.c
- pipewire-probe
- pipewire-connect-probe.c
- pipewire-connect-probe
- wayland-globals.c
- wayland-globals
- wayland-globals.log
- wayland-globals-authorized.log
- wayland-dev-local/libwayland-dev_1.18.0-1ubuntu0.1_arm64.deb
- wayland-dev-local/root/

### 5.2 用户配置改动

新增用户级文件：

~~~text
~/.local/share/applications/kwin-screencast-probe.desktop
~~~

用途：授权独立测试程序枚举 KWin Screencast Wayland Global。

该文件是诊断辅助文件，不是最终修复。明天继续排查时建议暂时保留，避免丢失当前可复现的授权条件。完成验证后再决定是否删除。

### 5.3 系统软件包状态

本轮没有执行以下操作：

- 没有安装 libpipewire-0.3-dev 0.3.33。
- 没有安装 libspa-0.2-dev 0.3.33。
- 没有安装 libwayland-dev。
- 没有替换 PipeWire 0.3.20 运行库。
- 没有替换 KWin。
- 没有替换 xdg-desktop-portal。
- 没有升级 KDE Frameworks 或 Qt。

仅下载/独立解包开发包，并在用户工作目录中编译测试程序。

## 6. 明日工作计划

明天首先不重编译、不升级、不覆盖系统文件，按交接文档执行：

1. 检查 XDG Portal 的 .portal Backend 元数据和 D-Bus service 文件。
2. 检查 portals.conf、XDG_CURRENT_DESKTOP、WAYLAND_DISPLAY 等环境。
3. 查看 KDE Backend 的 SIGABRT/Core Dump 详情。
4. 检查 KDE Backend 的动态依赖和启动日志，判断是否为运行时崩溃。
5. 确认 Frontend 是否选中 KDE Backend，以及 ScreenCast Skeleton 未导出的具体原因。
6. Frontend ScreenCast 接口恢复后，再调用 CreateSession、SelectSources、Start。
7. 调用公共 Frontend 的 OpenPipeWireRemote，验证返回 FD。
8. 再检查 PipeWire 是否出现真正的 KWin Screencast 视频节点及帧数据。

## 7. 验收标准

只有同时满足以下条件，才可以将问题标记为修复完成：

- [ ] Frontend introspect 存在 org.freedesktop.portal.ScreenCast。
- [ ] Frontend AvailableSourceTypes 返回有效值。
- [ ] CreateSession 成功。
- [ ] SelectSources 成功。
- [ ] Start 成功并产生有效结果。
- [ ] OpenPipeWireRemote 成功返回可用 FD。
- [ ] PipeWire 中出现与 KWin Screencast 对应的视频节点/流。
- [ ] 实际应用能够完成屏幕共享或录屏。
- [ ] 重启桌面会话后仍然有效。

---

**本轮结论：已完成 KWin、Wayland、PipeWire Core 和 KDE Backend 的分层检查；故障已收敛到 Portal Frontend 未导出 ScreenCast，Backend 历史 SIGABRT 是明天的首要调查线索。尚未修复，尚未完成端到端视频流验证。**
