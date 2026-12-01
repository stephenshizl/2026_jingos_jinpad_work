# 01 - JingPad C1 / JingOS SSH 安装与配置报告

**整理日期：** 2026-12-01  
**状态：** SSH 已实测连接

## 1. 当前设备与已验证结果

- JingOS v1.2.0 Preview Edition
- Ubuntu 20.04 / `arm64`
- Kernel：`4.14.133-202201191758+`
- 用户：`stephen`
- 当前 Wi-Fi 地址：`192.168.9.34`
- Windows SSH 客户端：`192.168.9.104`
- SSH 端口：`22`

已实际建立连接：

```powershell
ssh stephen@192.168.9.34
```

APT 历史确认 2026-11-29 安装过 `openssh-server` 和 `openssh-sftp-server`，版本为 `1:8.2p1-4ubuntu0.13`。

## 2. 新设备安装 SSH Server

在 JingPad 本机终端执行：

```bash
sudo apt update
sudo apt install -y openssh-server
sudo systemctl unmask ssh.service
sudo ssh-keygen -A
sudo /usr/sbin/sshd -t
sudo systemctl enable --now ssh.service

systemctl is-active ssh.service
systemctl is-enabled ssh.service
sudo ss -lntp | grep ':22'
```

获取本机地址：

```bash
ip -br addr
hostname -I
```

Windows 连接：

```powershell
ssh stephen@<JingPad的IP>
```

复制文件：

```powershell
scp "F:\path\file.deb" `
  "stephen@<JingPad的IP>:~/Applications/installers/"
```

## 3. 没有证据支持的修改

没有可靠记录证明 JingPad C1 曾修改过以下配置：

- `/etc/ssh/sshd_config` 中的端口；
- `PasswordAuthentication`；
- `PermitRootLogin`；
- `PubkeyAuthentication`；
- `~/.ssh/authorized_keys` 中新增的公钥。

因此本报告不把这些写成“已经修改”。当前 SSH 连接成功是已验证事实。

## 4. 安全建议

- 仅在可信 LAN / Tailscale 网络中开放 SSH；
- 不要把 TCP 22 直接映射到公网；
- 后续可以增加 ED25519 公钥认证，但需逐台验证后再关闭密码登录；
- 修改 SSH 配置后先执行 `sudo sshd -t`。