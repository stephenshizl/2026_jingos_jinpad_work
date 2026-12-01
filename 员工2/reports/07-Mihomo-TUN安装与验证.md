# 07 - JingPad C1 Mihomo TUN 安装与网络验证报告

**整理日期：** 2026-12-01  
**状态：** 当前网络下 TUN / DNS / TCP / UDP 已实测；跨 Wi-Fi 自动切换仍需验证

## 1. 当前设备网络

当时实测环境：

```text
JingPad wlan0: 192.168.9.34/24
Gateway:       192.168.9.1
Windows proxy: 192.168.9.217:7897
LXC bridge:    10.0.3.0/24
```

Windows 代理节点使用 SOCKS5：

```yaml
proxies:
  - name: WIN-SOCKS5
    type: socks5
    server: 192.168.9.217
    port: 7897
    udp: true
```

## 2. Mihomo 基本配置

主配置路径：

```text
~/Applications/mihomo/config/config.yaml
```

systemd 服务：

```text
mihomo-jingos.service
```

已检查服务 active，混合代理端口为：

```text
127.0.0.1:7890
```

主要配置：

```yaml
mixed-port: 7890
allow-lan: false
bind-address: 127.0.0.1
mode: rule
log-level: info
ipv6: false
```

## 3. TUN 配置

当前验证成功的核心参数：

```yaml
tun:
  enable: true
  device: mihomo
  stack: gvisor
  mtu: 1400

  auto-route: true
  auto-redirect: false
  auto-detect-interface: true
  strict-route: false

  dns-mode: disabled
  dns-hijack:
    - any:53
    - tcp://any:53

  iproute2-table-index: 2022
  iproute2-rule-index: 9000

  route-exclude-address:
    - 192.168.9.0/24
    - 10.0.3.0/24
    - 127.0.0.0/8
    - 169.254.0.0/16
```

当时实际路由规则包含：

```text
9000: from all to 198.18.0.0/30 lookup 2022
9001: not from all lookup main suppress_prefixlength 0
9001: from all iif mihomo goto 9010
9002: not from all iif lo lookup 2022
```

互联网目的地址通过 `mihomo` 接口和 table 2022 路由；LAN 与 SSH 连接保持 wlan0 直连。

## 4. DNS

Mihomo DNS：

```yaml
dns:
  enable: true
  listen: 127.0.0.1:53
  ipv6: false
  enhanced-mode: redir-host
```

systemd-resolved 曾配置：

```bash
sudo resolvectl dns wlan0 127.0.0.1
sudo resolvectl domain wlan0 '~.'
sudo resolvectl flush-caches
```

验证：

```bash
resolvectl status wlan0
resolvectl query www.google.com
getent ahostsv4 www.google.com
```

实测成功返回 Google IPv4 地址。

## 5. 已完成的功能验证

### LAN / SSH / Windows 代理直连路由

```bash
ip route get 192.168.9.217
ip route get 192.168.9.104
ip route get 192.168.9.1
```

三者均从 wlan0 直连，避免代理回环和 SSH 断线。

### TUN 外网路由

```bash
ip route get 8.8.8.8
```

实测通过：

```text
via 198.18.0.2 dev mihomo table 2022
```

### 不使用显式代理的 HTTPS

```bash
wget --no-proxy --spider -S \
  --timeout=20 --tries=1 \
  https://www.google.com
```

实测 HTTP 200。

### UDP DNS

曾用 Python 直接向 `8.8.8.8:53` 发起 UDP DNS 请求，收到来源为 `8.8.8.8:53` 的匹配事务 ID 响应，回答数量为 1。

因此当时 TCP HTTPS、UDP DNS 和 TUN 自动路由均有实测成功记录。

## 6. 开机启动与日志

检查：

```bash
systemctl is-active mihomo-jingos.service
systemctl is-enabled mihomo-jingos.service
systemctl status mihomo-jingos.service --no-pager -l
```

日志：

```bash
journalctl -u mihomo-jingos.service -b --no-pager
```

配置文件修改前应备份：

```bash
cd ~/Applications/mihomo
mkdir -p backup

cp config/config.yaml \
  "backup/config.yaml.$(date +%Y%m%d-%H%M%S)"
```

## 7. Wi-Fi 换网时必须注意

当前配置中以下地址是公司网络下的值：

- 上游 Windows SOCKS5：`192.168.9.217:7897`
- 公司 LAN：`192.168.9.0/24`
- LXC：`10.0.3.0/24`

回家、出差后，不能继续假定 Windows 代理仍在 `192.168.9.217`，也不能把旧 LAN 网段当成新 LAN 网段。

每次换网至少检查：

```bash
ip -br addr show wlan0
ip route
ip route get <Windows代理IP>
ip route get <SSH客户端IP>
resolvectl status wlan0
systemctl status mihomo-jingos.service --no-pager
```

必须确保当前 Wi-Fi 网段不被误送入 TUN、SSH 客户端地址仍能直连、上游代理可达、DNS 指向正确的本机 Mihomo，且 TUN 排除网段与当前网络匹配。

## 8. 多网络管理脚本的边界

用户提供的 `jingpad-mihomo-manager-install.sh` 将作为后续部署材料复制到每台设备。

本次上传前已读取并复核该脚本，原脚本随本目录一并上传至 `scripts/jingpad-mihomo-manager-install.sh`。脚本实际实现的内容如下：

- 使用 NetworkManager 的 `nmcli` 检测 `wlan0` 的连接名/SSID、IPv4、网关和 DNS；
- 根据当前地址动态计算 LAN CIDR，并写入 Mihomo 直连规则及 TUN 排除网段；
- 按 SSID/连接名匹配 `company.conf`、`home.conf`、`travel.conf`；
- 在 NetworkManager dispatcher 的 Wi-Fi up / DHCP change 事件中调用 `mihomoctl apply`；
- 在代理不可达或网络未就绪时停止 TUN 并尝试恢复 DHCP DNS；
- 提供 `mihomoctl network|apply|status|test|logs` 等命令。

脚本当前默认配置仍需注意：

- `company.conf`：已启用，SSID 为 `youyou_hs_5G`，上游 SOCKS5 为 `192.168.9.217:7897`；
- `home.conf`：默认禁用，SSID 是占位值，代理地址为空；
- `travel.conf`：默认禁用，代理地址为空；只有明确填写并启用后才可作为通配回退配置；
- 脚本固定使用用户 `stephen`、目录 `/home/stephen/Applications/mihomo`、接口 `wlan0`，依赖 NetworkManager、`nmcli`、`resolvectl`、systemd 和 Python 3。

因此，脚本具备多网络配置切换的实现框架，但家庭/出差配置尚未填入，且跨 Wi-Fi 自动切换尚无实测记录。不能把它描述成已经完成公司、家庭、出差三种网络的端到端验证。

批量脚本仅在显式选择 `--with-mihomo` 并再次确认后才运行该文件。运行前应先编辑各网络 profile；运行后检查服务、DNS、路由和 SSH 连通性。

**不要在唯一的 SSH 远程会话中直接试验未知路由变更。**