# 02 - ChatGPT ARM64 桌面版安装报告

**整理日期：** 2026-12-01  
**状态：** 已解包并注册系统应用入口；图形界面最终验收需在 JingOS Home 完成

## 1. 安装材料

Windows 文件：`chatgpt_arm64.deb`

当前设备路径：

```text
~/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT
~/Applications/chatgpt-test/launch-chatgpt.sh
~/.local/share/applications/chatgpt.desktop
/usr/share/applications/chatgpt.desktop
```

已检查主程序为 ARM64 ELF，文件大小约 309 MB；`ldd` 未发现 `not found` 动态库。

## 2. 解包方式

本项目采用从 deb 解包到用户目录的方式：

```bash
mkdir -p ~/Applications/chatgpt-test/extracted

dpkg-deb -x \
  ~/Applications/installers/chatgpt_arm64.deb \
  ~/Applications/chatgpt-test/extracted
```

验证：

```bash
file ~/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT

ldd ~/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT \
  | grep -i 'not found' \
  || echo "没有发现缺失动态库"
```

## 3. 历史启动脚本

历史启动脚本使用 Windows Clash Verge 的代理地址 `192.168.9.217:7897`，并加入 Electron X11/软件渲染参数：

```bash
#!/bin/bash
APP="$HOME/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT"
PROXY_HOST="192.168.9.217"
PROXY_PORT="7897"
PROXY_URL="http://${PROXY_HOST}:${PROXY_PORT}"

exec >> "$HOME/chatgpt-launch.log" 2>&1

if [ ! -x "$APP" ]; then
    echo "[ERROR] ChatGPT程序不存在：$APP"
    exit 127
fi

if timeout 3 bash -c "echo > /dev/tcp/${PROXY_HOST}/${PROXY_PORT}" 2>/dev/null; then
    export http_proxy="$PROXY_URL"
    export https_proxy="$PROXY_URL"
    export HTTP_PROXY="$PROXY_URL"
    export HTTPS_PROXY="$PROXY_URL"
    export NO_PROXY="localhost,127.0.0.1,::1"
    export no_proxy="$NO_PROXY"

    exec "$APP" \
        --disable-gpu \
        --disable-gpu-compositing \
        --ozone-platform=x11 \
        --proxy-server="$PROXY_URL" "$@"
else
    unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY
    exec "$APP" \
        --disable-gpu \
        --disable-gpu-compositing \
        --ozone-platform=x11 "$@"
fi
```

批量脚本改为优先检测本机 Mihomo `127.0.0.1:7890`，避免把某个 Wi-Fi 下的 Windows 地址固化到所有设备。

## 4. 桌面入口

当前用户入口：

```ini
[Desktop Entry]
Version=1.0
Type=Application
Name=ChatGPT
GenericName=AI Assistant
Comment=OpenAI ChatGPT Desktop
Exec=/home/stephen/Applications/chatgpt-test/launch-chatgpt.sh %U
Icon=applications-internet
Terminal=false
Categories=Network;Utility;
StartupNotify=true
```

JingOS Home 未显示应用入口时，已执行系统级注册：

```bash
sudo install -m 644 \
  ~/.local/share/applications/chatgpt.desktop \
  /usr/share/applications/chatgpt.desktop

kbuildsycoca5 --noincremental
```

当前确认 `/usr/share/applications/chatgpt.desktop` 存在。`update-desktop-database` 未安装；这不是本次注册成功的必要条件。

## 5. 验收状态

已确认：

- ARM64 主程序存在；
- `ldd` 没有缺失动态库；
- 启动脚本存在；
- 用户级和系统级 `.desktop` 文件存在；
- 系统级入口已经注册。

尚需在设备本机图形会话确认：

1. JingOS Home / 应用列表中是否显示 ChatGPT；
2. 点击图标能否正常打开窗口；
3. 重启后入口是否仍显示。

通过 SSH 执行 GUI 程序时，`DISPLAY` 可能为空。曾经从 SSH 运行 `nohup` 返回 Exit 1，不能据此认定图形桌面启动失败。应从 JingOS 图形桌面点击图标验收。

日志：

```bash
tail -n 150 ~/chatgpt-launch.log
```