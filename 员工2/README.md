# JingPad C1 / JingOS ARM64 部署资料（员工2）

整理基准：2026-12-04

本目录直接保存 Markdown 报告和部署脚本，不制作 ZIP 压缩包。

## 目录结构

```text
员工2/
├── README.md
├── ASSETS-Windows安装材料.md
├── reports/
│   ├── 00-当前工作状态总览.md
│   ├── 01-SSH安装与配置.md
│   ├── 02-ChatGPT桌面版安装.md
│   ├── 03-Antigravity桌面版安装.md
│   ├── 04-AI命令行工具安装.md
│   ├── 05-向日葵安装与被控问题.md
│   ├── 06-VSCode安装.md
│   ├── 07-Mihomo-TUN安装与验证.md
│   ├── 08-TigerVNC-独立虚拟桌面部署报告_20261204.md
│   └── 09-TigerVNC-HANDOFF_20261204.md
├── skills/
│   ├── jingpad-tigervnc-operations/
│   │   ├── SKILL.md
│   │   └── references/operations-and-diagnostics.md
│   ├── jingpad-vnc-ssh-access/SKILL.md
│   └── jingpad-vnc-troubleshooting/SKILL.md
└── scripts/
    ├── install-jingpad.sh
    ├── deploy-two-jingpads.ps1
    ├── verify-jingpad.sh
    └── jingpad-mihomo-manager-install.sh
```

## 设备基线

- JingOS v1.2.0 Preview Edition
- Ubuntu 20.04 兼容环境，ARM64 / aarch64
- Kernel：`4.14.133-202201191758+`
- glibc：2.31
- Node.js：22.23.5，npm：10.9.9
- 当前已验证 SSH：`stephen@192.168.9.34:22`

## 工作报告

| 文件 | 内容 | 当前结论 |
|---|---|---|
| `00-当前工作状态总览.md` | 当前部署状态与未完成项 | 汇总 |
| `01-SSH安装与配置.md` | OpenSSH Server 安装、启用、连接验证 | 已连接；未证明改过认证/端口参数 |
| `02-ChatGPT桌面版安装.md` | ARM64 deb 解包、启动器、桌面入口 | 已注册；GUI/重启后 Home 显示仍需本机验收 |
| `03-Antigravity桌面版安装.md` | ARM64 tar.gz 解包、启动器、桌面入口 | 程序和入口已存在；重启后 GUI 需验收 |
| `04-AI命令行工具安装.md` | Codex、Gemini、Claude Code、agy | npm 安装方法及版本记录 |
| `05-向日葵安装与被控问题.md` | awesun 安装、GUI 闪退规避、被控排查 | 服务正常；其他设备控制 JingOS 仍未解决 |
| `06-VSCode安装.md` | VS Code ARM64 deb 安装 | APT 安装记录成功 |
| `07-Mihomo-TUN安装与验证.md` | TUN、路由、DNS、TCP/UDP 和多网络管理器 | 当前网络已验证；home/travel profile 与跨网测试待完成 |
| `08-TigerVNC-独立虚拟桌面部署报告_20261204.md` | TigerVNC + XFCE 独立虚拟桌面安装、配置、安全边界及验收 | Viewer 已连接；手动启停，不影响原 JingOS Wayland |
| `09-TigerVNC-HANDOFF_20261204.md` | TigerVNC 当前状态、命令、待办和交接约束 | 已交接；ASUS 公网 SSH 转发待外网验收 |
| `10-ToDesk替换向日葵可行性评估与验证方案_20261204.md` | 向日葵故障复盘、ToDesk ARM64/Wayland 官方资料、兼容性分析和安全验证流程 | 调研已完成；ToDesk 尚未在 JingPad 安装实测 |

## TigerVNC Skills

本次新增三个 Claude Code Skills：

| Skill | 用途 |
|---|---|
| `jingpad-tigervnc-operations` | VNC 手动启动、停止、状态检查、配置核验 |
| `jingpad-vnc-ssh-access` | Windows SSH 隧道、ASUS SSH 端口转发、DDNS 和安全访问 |
| `jingpad-vnc-troubleshooting` | TigerVNC、XFCE、终端、监听端口和连接故障排查 |

安装到 Claude Code 个人 Skills：

```bash
mkdir -p ~/.claude/skills
cp -a 员工2/skills/jingpad-tigervnc-operations ~/.claude/skills/
cp -a 员工2/skills/jingpad-vnc-ssh-access ~/.claude/skills/
cp -a 员工2/skills/jingpad-vnc-troubleshooting ~/.claude/skills/
```

如果当前工作目录已经位于 `员工2` 内，则将命令中的 `员工2/skills/` 改为 `skills/`。

## Windows 安装材料

默认材料目录：

`F:\work-2026-b\2026-11-30-antigravity-gpt-arm64\`

需要放置以下六个文件（文件名保持一致）：

```text
Antigravity.tar.gz
awesun_16.8.0.34767_arm64.deb
chatgpt_arm64.deb
code_1.148.0-1795525917_arm64.deb
jingpad-mihomo-manager-install.sh
node-v22.23.5-linux-arm64.tar.xz
```

材料说明见同级 `ASSETS-Windows安装材料.md`。

## 后续两台 JingPad 批量部署

在 Windows PowerShell 中执行（假设已将本仓库克隆到本机）：

```powershell
Set-ExecutionPolicy -Scope Process Bypass

.\scripts\deploy-two-jingpads.ps1 `
  -User stephen `
  -AssetDir "F:\work-2026-b\2026-11-30-antigravity-gpt-arm64"
```

不传 `-Devices` 时脚本会依次询问两台设备的 IP/主机名。也可显式指定：

```powershell
.\scripts\deploy-two-jingpads.ps1 `
  -User stephen `
  -Devices @("192.168.9.35","192.168.9.36") `
  -AssetDir "F:\work-2026-b\2026-11-30-antigravity-gpt-arm64"
```

脚本通过 SSH/SCP 复制安装材料和 `install-jingpad.sh`，再在远端运行安装。设备地址、用户名按实际网络修改。

默认不执行 Mihomo 管理器。只有已编辑公司/家庭/出差 profile 并确认路由/DNS策略后，才使用 `-WithMihomo`；安装脚本还会在设备端再次要求确认。

## 单台设备执行

材料和 `install-jingpad.sh` 放入设备的 `~/Applications/installers/` 后：

```bash
cd ~/Applications/installers
chmod +x install-jingpad.sh
bash ./install-jingpad.sh
```

完成后运行验证脚本：

```bash
bash ~/Applications/installers/verify-jingpad.sh
```

## 重要未完成项

1. 向日葵 GUI 闪退通过 `unset LD_LIBRARY_PATH`、`GDK_BACKEND=x11` wrapper 规避；但其他电脑控制 JingOS 的屏幕采集链路仍未修复。ToDesk 官方资料显示 ARM64 下载类别及 Wayland 支持更新，具体 JingOS 兼容性尚待设备实测，详见报告 10。
2. ChatGPT / Antigravity 桌面入口已建立；应在 JingOS 图形桌面验证 Home 图标、启动和重启持久性。
3. Mihomo 当前公司 profile 使用 `youyou_hs_5G` 与 `192.168.9.217:7897`；家庭和出差 profile 仍是占位配置，不能假定换网后已自动工作。
4. JingOS 曾出现首次启动停留静态 Logo、第二次重启才正常启动的现象；尚无已验证修复结论。
5. TigerVNC 已在本地 Viewer 验证成功；公网访问仅规划为 ASUS SSH 端口转发，尚需从外网完成端到端测试。VNC TCP 5901 不得直接暴露公网。

