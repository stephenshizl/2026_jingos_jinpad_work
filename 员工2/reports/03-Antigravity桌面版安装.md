# 03 - Google Antigravity ARM64 桌面版安装报告

**整理日期：** 2026-12-01  
**状态：** ARM64 程序已存在，桌面入口已注册

## 1. 安装材料与实际路径

Windows 原始文件：

```text
F:\work-2026-b\2026-11-30-antigravity-gpt-arm64\Antigravity.tar.gz
```

曾通过 Windows PowerShell 复制到 JingPad：

```powershell
scp "F:\work-2026-b\2026-11-30-antigravity-gpt-arm64\Antigravity.tar.gz" `
  "stephen@192.168.9.34:~/Applications/installers/"
```

当前设备确认：

```text
/home/stephen/Applications/installers/Antigravity.tar.gz
/home/stephen/Applications/Antigravity-arm64/antigravity
```

主程序曾检查为 ARM64 ELF，大小约 211 MB。

## 2. 解包

```bash
mkdir -p ~/Applications
tar -xzf ~/Applications/installers/Antigravity.tar.gz -C ~/Applications

ls -lh ~/Applications/Antigravity-arm64/antigravity
file ~/Applications/Antigravity-arm64/antigravity
```

## 3. 启动脚本

当前实际主程序路径：

```text
$HOME/Applications/Antigravity-arm64/antigravity
```

原启动脚本策略：

- 启动前确认主程序存在；
- 清除可能遗留的代理环境变量；
- 检测 Windows Clash Verge `192.168.9.217:7897`；
- 代理可用时设置代理环境变量和 Electron `--proxy-server`；
- 加入 `--disable-gpu`、`--disable-gpu-compositing`、`--ozone-platform=x11`。

批量脚本生成统一入口：

```text
~/Applications/bin/launch-antigravity.sh
```

并默认检测本机 Mihomo `127.0.0.1:7890`。如本机 Mihomo 未启动，则尝试直连。

## 4. 桌面入口

历史入口：

```ini
[Desktop Entry]
Version=1.0
Type=Application
Name=Antigravity
Comment=Google AI Coding IDE
Exec=/home/stephen/Applications/antigravity-test/launch-antigravity.sh %U
Icon=applications-development
Terminal=false
Categories=Development;IDE;
StartupNotify=true
```

曾出现启动脚本指向旧目录的问题。当前实际可执行文件在 `~/Applications/Antigravity-arm64/antigravity`。批量脚本会重建统一启动脚本，避免旧路径残留。

系统级注册：

```bash
sudo install -m 644 \
  ~/.local/share/applications/antigravity.desktop \
  /usr/share/applications/antigravity.desktop

kbuildsycoca5 --noincremental
```

## 5. 验收

```bash
ls -lh ~/Applications/Antigravity-arm64/antigravity
~/Applications/bin/launch-antigravity.sh
```

应在 JingOS 图形桌面点击应用图标验收；SSH 会话没有 DISPLAY 时不能作为桌面启动验收。

当前已确认程序文件存在、启动脚本存在、系统级桌面入口已创建。重启后 Home 显示及 GUI 启动应单独验收。