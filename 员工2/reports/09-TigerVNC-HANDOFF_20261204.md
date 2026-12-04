# HANDOFF：JingPad T7510 TigerVNC 远程桌面

- 日期：2026-12-04
- 当前状态：TigerVNC Viewer 已成功连接，XFCE 桌面可用
- 用户：`stephen`
- 系统：JingOS / Ubuntu 20.04 ARM64
- 方案：TigerVNC 1.10.x + XFCE 4.14
- 运行策略：SSH 手动启动、手动停止

## 1. 一句话交接

已在 JingPad 安装 TigerVNC ARM64 服务端和 XFCE。Windows TigerVNC Viewer 已成功连接到 `JingOS:1 (stephen)` 并显示独立 XFCE 桌面；用户随后确认终端可以正常打开。用户明确要求不能影响 JingOS，因此不设置开机自启动，不修改 Simple Login、Wayland 或 KDE 启动流程。

## 2. 已完成

- [x] 确认 ARM64 / `arm64` 用户空间。
- [x] 确认 Ubuntu 20.04 Focal 软件源。
- [x] 确认原桌面为 Plasma Mobile 5.20.5 + Wayland。
- [x] 确认 Simple Login Manager 使用 `plasma-mobile.desktop`。
- [x] 安装 `tigervnc-standalone-server`。
- [x] 安装 `tigervnc-common`，补齐 `tigervncpasswd`。
- [x] 安装 XFCE 4.14 和 `xfce4-terminal`。
- [x] `dbus-x11` 已存在。
- [x] 设置 VNC 主密码及 view-only 密码。
- [x] 密码文件权限为 `0600`。
- [x] Windows TigerVNC Viewer 成功显示独立 XFCE 桌面。
- [x] 用户确认 XFCE Terminal 目前可用。
- [x] 确定不配置 systemd 开机自启动。

## 3. 关键环境

```text
Architecture: arm64 / aarch64
OS userspace: Ubuntu 20.04 Focal based JingOS
Plasma: 5.20.5
Original session: Plasma Mobile Wayland
Login manager: JingOS Simple Login Manager
TigerVNC package: 1.10.1+dfsg-3ubuntu0.20.04.1
Xtigervnc version string: TigerVNC 1.10.0
XFCE: 4.14
VNC display: :1
VNC port: 5901
Geometry: 1280x800
Depth: 24
Linux user: stephen
```

## 4. 重要路径

| 路径 | 说明 |
|---|---|
| `~/.vnc/passwd` | VNC 密码文件，敏感，不得提交 Git |
| `~/.vnc/Xvnc-session` | VNC XFCE 启动脚本 |
| `~/.vnc/JingOS:1.log` | VNC 会话日志 |
| `~/.Xauthority` | X11 授权文件 |
| `/usr/bin/tigervncserver` | 启动包装程序 |
| `/usr/bin/Xtigervnc` | 虚拟 X Server |
| `/etc/X11/Xvnc-session` | 系统默认 VNC 会话脚本 |

不要把 VNC 密码、SSH 私钥或真实口令写入报告、Skill 或 Git。

## 5. 预期启动脚本

`~/.vnc/Xvnc-session` 预期内容：

```sh
#!/bin/sh

unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
unset WAYLAND_DISPLAY

export XDG_SESSION_TYPE=x11

exec dbus-launch --exit-with-session startxfce4
```

先核验设备当前文件，不要未经检查就覆盖：

```bash
cat ~/.vnc/Xvnc-session
ls -l ~/.vnc/passwd ~/.vnc/Xvnc-session
```

## 6. 常用命令

### 启动

以 `stephen` 普通用户执行，不要 sudo：

```bash
tigervncserver :1 \
  -localhost yes \
  -SecurityTypes VncAuth \
  -rfbport 5901 \
  -geometry 1280x800 \
  -depth 24 \
  -xstartup /home/stephen/.vnc/Xvnc-session
```

### 状态

```bash
tigervncserver -list
ss -lntp | grep 5901
pgrep -af Xtigervnc
```

监听地址应为 `127.0.0.1:5901` 和/或 `::1:5901`，不得为 `0.0.0.0:5901` 或 `[::]:5901`。

### 日志

```bash
tail -n 100 ~/.vnc/JingOS:1.log
```

### 停止

```bash
tigervncserver -kill :1
```

只关闭独立 `:1`，不应影响本机 Wayland 桌面。

## 7. Windows 连接

局域网/可达 IP：

```powershell
ssh -N -L 5901:127.0.0.1:5901 stephen@JingPad_IP
```

Viewer：

```text
127.0.0.1:5901
```

公网 ASUS 路由器方案（尚未验收）：

```text
WAN TCP 22222 -> JingPad_LAN_IP TCP 22
```

Windows：

```powershell
ssh -p 22222 -N -L 5901:127.0.0.1:5901 stephen@DDNS_HOSTNAME
```

Viewer 仍连接 `127.0.0.1:5901`。禁止 WAN 直接转发 TCP 5901。

## 8. 待办事项

1. 再次检查 `ss -lntp | grep 5901`，确认只监听 loopback。
2. 测试关闭 Viewer 和 SSH 隧道后，VNC 进程仍保持。
3. 测试 `tigervncserver -kill :1` 不影响 Wayland。
4. 若需要公网访问，单独配置 ASUS SSH 转发，并从外网/手机热点验证。
5. 确认 DejaVu Sans Mono 字体是否已应用。
6. 测试 VS Code、Claude Code、Codex、Gemini CLI 在 XFCE VNC 桌面中的实际运行。
7. 观察长时间运行时的 CPU、内存和网络占用。

## 9. 严格禁止

除非用户明确授权，不得：
- 修改 `/usr/bin/simplelogin.sh`；
- 修改 `simplelogin.service`；
- 更改默认 Wayland 会话；
- 安装/切换 Xorg 作为物理桌面；
- 创建 VNC systemd 自启动服务；
- 设置 VNC 开机自启动；
- 执行无关 `apt upgrade`；
- 直接开放公网 5901；
- 以 root 启动 VNC；
- 删除 `~/.Xauthority` 或整个 `~/.vnc`；
- 未检查就覆盖 `~/.vnc/Xvnc-session`。

## 10. 下一位执行者的首轮只读检查

```bash
echo "=== sessions ==="
tigervncserver -list

echo "=== port ==="
ss -lntp | grep 5901 || true

echo "=== processes ==="
pgrep -af 'Xtigervnc|xfce4-session|xfce4-panel|xfwm4' || true

echo "=== config ==="
ls -l ~/.vnc/passwd ~/.vnc/Xvnc-session
cat ~/.vnc/Xvnc-session

echo "=== log ==="
tail -n 80 ~/.vnc/JingOS:1.log
```

当前 VNC 已经可用。不要为了“优化”而重装软件或改动原桌面启动链路。
