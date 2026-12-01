# 06 - Visual Studio Code ARM64 安装报告

**整理日期：** 2026-12-01  
**状态：** APT 安装记录确认成功

## 1. 安装材料

```text
code_1.148.0-1795525917_arm64.deb
```

Windows 原始目录：

```text
F:\work-2026-b\2026-11-30-antigravity-gpt-arm64\
```

## 2. 实际安装命令

APT 历史记录确认使用：

```bash
sudo apt install ./code_1.148.0-1795525917_arm64.deb
```

安装记录：

```text
Package: code
Architecture: arm64
Version: 1.148.0-1795525917
```

## 3. 后续设备安装

批量安装脚本执行：

```bash
sudo apt-get install -y \
  "$HOME/Applications/installers/code_1.148.0-1795525917_arm64.deb"
```

APT 会根据本机包索引处理依赖。

## 4. 验证

```bash
dpkg -l code
code --version
command -v code
```

桌面图形启动应从 JingOS Home / 应用列表点击 VS Code 验证，不要用 SSH 的无 DISPLAY 会话判断 GUI 是否能打开。