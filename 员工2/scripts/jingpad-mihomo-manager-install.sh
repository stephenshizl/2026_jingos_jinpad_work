#!/usr/bin/env bash
set -Eeuo pipefail

BASE="/home/stephen/Applications/mihomo"
PROFILE_DIR="$BASE/profiles"
SCRIPT_DIR="$BASE/scripts"
CFG="$BASE/config/config.yaml"

if [[ "$(id -un)" != "stephen" ]]; then
    echo "请使用 stephen 用户运行，不要 sudo bash 本安装脚本。"
    exit 1
fi

command -v sudo >/dev/null || { echo "缺少 sudo"; exit 1; }
command -v nmcli >/dev/null || { echo "缺少 nmcli/NetworkManager"; exit 1; }
command -v resolvectl >/dev/null || { echo "缺少 resolvectl/systemd-resolved"; exit 1; }
[[ -x "$BASE/bin/mihomo" ]] || { echo "找不到 $BASE/bin/mihomo"; exit 1; }

sudo -v
mkdir -p "$PROFILE_DIR" "$SCRIPT_DIR" "$BASE/config" "$BASE/logs" "$BASE/backup"

if [[ -f "$CFG" ]]; then
    cp -a "$CFG" "$BASE/backup/config.yaml.before-network-manager.$(date +%Y%m%d-%H%M%S)"
fi

# Current known network. MATCH_SSID is also matched against the NetworkManager
# connection profile name, because the connection name may differ from SSID.
if [[ ! -f "$PROFILE_DIR/company.conf" ]]; then
cat > "$PROFILE_DIR/company.conf" <<'PROFILE'
PROFILE_NAME="company"
ENABLED="1"
MATCH_SSID="youyou_hs_5G"
PROXY_TYPE="socks5"
PROXY_SERVER="192.168.9.217"
PROXY_PORT="7897"
PROXY_UDP="true"
PROFILE
fi

if [[ ! -f "$PROFILE_DIR/home.conf" ]]; then
cat > "$PROFILE_DIR/home.conf" <<'PROFILE'
PROFILE_NAME="home"
ENABLED="0"
MATCH_SSID="CHANGE_ME_HOME_WIFI"
PROXY_TYPE="socks5"
PROXY_SERVER=""
PROXY_PORT="7897"
PROXY_UDP="true"
PROFILE
fi

if [[ ! -f "$PROFILE_DIR/travel.conf" ]]; then
cat > "$PROFILE_DIR/travel.conf" <<'PROFILE'
PROFILE_NAME="travel"
ENABLED="0"
# Set ENABLED=1 and configure a reachable remote SOCKS5 server to use this
# as the fallback profile for any Wi-Fi not matched by company/home.
MATCH_SSID="*"
PROXY_TYPE="socks5"
PROXY_SERVER=""
PROXY_PORT="7897"
PROXY_UDP="true"
PROFILE
fi

cat > "$SCRIPT_DIR/mihomoctl" <<'MIHOMOCTL'
#!/usr/bin/env bash
set -Eeuo pipefail

BASE="/home/stephen/Applications/mihomo"
IFACE="wlan0"
CFG="$BASE/config/config.yaml"
PROFILE_DIR="$BASE/profiles"
BIN="$BASE/bin/mihomo"
SERVICE="mihomo-jingos.service"

if (( EUID != 0 )); then
    exec sudo -E "$0" "$@"
fi

log() {
    printf '[%s] %s\n' "$(date '+%F %T')" "$*"
    logger -t mihomo-jingos -- "$*" 2>/dev/null || true
}

get_network() {
    local i
    CONNECTION=""
    SSID=""
    IP_CIDR=""
    GATEWAY=""
    DNS_SERVER=""
    LAN_CIDR=""

    for i in $(seq 1 15); do
        CONNECTION="$(nmcli -g GENERAL.CONNECTION device show "$IFACE" 2>/dev/null | head -n1 || true)"
        if [[ -n "$CONNECTION" && "$CONNECTION" != "--" ]]; then
            SSID="$(nmcli -g 802-11-wireless.ssid connection show "$CONNECTION" 2>/dev/null | head -n1 || true)"
            [[ -n "$SSID" ]] || SSID="$CONNECTION"
        fi
        IP_CIDR="$(ip -4 -o addr show dev "$IFACE" scope global 2>/dev/null | awk 'NR==1 {print $4}')"
        GATEWAY="$(ip -4 route show default dev "$IFACE" 2>/dev/null | awk '$1=="default" {for (i=1;i<=NF;i++) if ($i=="via") {print $(i+1); exit}}')"
        DNS_SERVER="$(nmcli -g IP4.DNS device show "$IFACE" 2>/dev/null | awk '/^[0-9]+\./ {print; exit}')"
        [[ -n "$DNS_SERVER" ]] || DNS_SERVER="$GATEWAY"
        if [[ -n "$SSID" && -n "$IP_CIDR" && -n "$GATEWAY" && -n "$DNS_SERVER" ]]; then
            break
        fi
        sleep 1
    done

    if [[ -z "$SSID" || -z "$IP_CIDR" || -z "$GATEWAY" || -z "$DNS_SERVER" ]]; then
        log "网络尚未就绪：接口=$IFACE SSID=${SSID:-none} IP=${IP_CIDR:-none} GW=${GATEWAY:-none} DNS=${DNS_SERVER:-none}"
        return 1
    fi

    LAN_CIDR="$(python3 - "$IP_CIDR" <<'PY'
import ipaddress, sys
print(ipaddress.ip_interface(sys.argv[1]).network)
PY
)"
}

load_profile() {
    local f
    PROFILE_FILE=""
    for f in "$PROFILE_DIR/company.conf" "$PROFILE_DIR/home.conf" "$PROFILE_DIR/travel.conf"; do
        [[ -f "$f" ]] || continue
        unset PROFILE_NAME ENABLED MATCH_SSID PROXY_TYPE PROXY_SERVER PROXY_PORT PROXY_UDP
        # Profile files are administrator-maintained shell assignments.
        # shellcheck disable=SC1090
        source "$f"
        [[ "${ENABLED:-0}" == "1" ]] || continue
        if [[ "${MATCH_SSID:-}" == "*" || "${MATCH_SSID:-}" == "$SSID" || "${MATCH_SSID:-}" == "$CONNECTION" ]]; then
            PROFILE_FILE="$f"
            break
        fi
    done
    [[ -n "$PROFILE_FILE" ]] || return 1
    unset PROFILE_NAME ENABLED MATCH_SSID PROXY_TYPE PROXY_SERVER PROXY_PORT PROXY_UDP
    # shellcheck disable=SC1090
    source "$PROFILE_FILE"
    PROFILE_NAME="${PROFILE_NAME:-$(basename "$PROFILE_FILE" .conf)}"
}

validate_profile() {
    [[ "${PROXY_TYPE:-}" == "socks5" ]] || { log "目前仅支持 socks5，检查 $PROFILE_FILE"; return 1; }
    [[ "${PROXY_SERVER:-}" =~ ^[A-Za-z0-9.-]+$ ]] || { log "代理地址为空或格式不支持：$PROFILE_FILE"; return 1; }
    [[ "${PROXY_PORT:-}" =~ ^[0-9]+$ ]] || { log "代理端口无效：$PROFILE_FILE"; return 1; }
    (( PROXY_PORT >= 1 && PROXY_PORT <= 65535 )) || { log "代理端口超出范围：$PROFILE_FILE"; return 1; }
    [[ "${PROXY_UDP:-true}" == "true" || "${PROXY_UDP:-true}" == "false" ]] || { log "PROXY_UDP 只能是 true/false"; return 1; }
}

proxy_reachable() {
    timeout 4 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$PROXY_SERVER" "$PROXY_PORT" >/dev/null 2>&1
}

collect_ipv6() {
    IPV6_ENABLED="false"
    V6_PREFIXES=()
    if ip -6 route show default dev "$IFACE" 2>/dev/null | grep -q '^default'; then
        IPV6_ENABLED="true"
        mapfile -t V6_PREFIXES < <(
            ip -6 route show dev "$IFACE" proto kernel 2>/dev/null |
            awk '$1 ~ /\// {print $1}' |
            grep -viE '^(fe80:|ff00:)' |
            sort -u || true
        )
    fi
}

render_config() {
    local tmp p
    local changed=0
    collect_ipv6
    mkdir -p "$BASE/config" "$BASE/backup" "$BASE/logs"
    tmp="${CFG}.tmp.$$"

    {
        cat <<YAML
# Generated by mihomoctl. Edit profiles/*.conf, not this file.
mixed-port: 7890
allow-lan: false
bind-address: 127.0.0.1
mode: rule
log-level: info
ipv6: ${IPV6_ENABLED}

proxies:
  - name: UPSTREAM
    type: socks5
    server: ${PROXY_SERVER}
    port: ${PROXY_PORT}
    udp: ${PROXY_UDP}

proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - UPSTREAM

dns:
  enable: true
  listen: 127.0.0.1:53
  ipv6: ${IPV6_ENABLED}
  enhanced-mode: redir-host
  default-nameserver:
    - ${DNS_SERVER}
  nameserver:
    - 'https://1.1.1.1/dns-query#PROXY'
    - 'https://8.8.8.8/dns-query#PROXY'
  nameserver-policy:
    '+.lan':
      - ${DNS_SERVER}
    '+.local':
      - ${DNS_SERVER}
    '+.home.arpa':
      - ${DNS_SERVER}

rules:
  - IP-CIDR,${LAN_CIDR},DIRECT,no-resolve
  - IP-CIDR,10.0.3.0/24,DIRECT,no-resolve
  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve
  - IP-CIDR,169.254.0.0/16,DIRECT,no-resolve
  - IP-CIDR,224.0.0.0/4,DIRECT,no-resolve
YAML
        if [[ "$IPV6_ENABLED" == "true" ]]; then
            cat <<'YAML'
  - IP-CIDR6,::1/128,DIRECT,no-resolve
  - IP-CIDR6,fc00::/7,DIRECT,no-resolve
  - IP-CIDR6,fe80::/10,DIRECT,no-resolve
  - IP-CIDR6,ff00::/8,DIRECT,no-resolve
YAML
            for p in "${V6_PREFIXES[@]}"; do
                printf '  - IP-CIDR6,%s,DIRECT,no-resolve\n' "$p"
            done
        fi
        cat <<YAML
  - MATCH,PROXY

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
    - ${LAN_CIDR}
    - 10.0.3.0/24
    - 127.0.0.0/8
    - 169.254.0.0/16
    - 224.0.0.0/4
YAML
        if [[ "$IPV6_ENABLED" == "true" ]]; then
            cat <<'YAML'
    - ::1/128
    - fc00::/7
    - fe80::/10
    - ff00::/8
YAML
            for p in "${V6_PREFIXES[@]}"; do
                printf '    - %s\n' "$p"
            done
        fi
    } > "$tmp"

    if ! "$BIN" -t -d "$BASE" -f "$tmp" > "$BASE/logs/config-test.log" 2>&1; then
        cat "$BASE/logs/config-test.log" >&2
        rm -f "$tmp"
        log "配置验证失败，原配置未覆盖"
        return 1
    fi

    if [[ -f "$CFG" ]] && ! cmp -s "$tmp" "$CFG"; then
        cp -a "$CFG" "$BASE/backup/config.yaml.$(date +%Y%m%d-%H%M%S)"
        changed=1
    elif [[ ! -f "$CFG" ]]; then
        changed=1
    fi

    if (( changed )); then
        mv "$tmp" "$CFG"
        log "已更新配置：profile=$PROFILE_NAME SSID=$SSID LAN=$LAN_CIDR GW=$GATEWAY DNS=$DNS_SERVER IPv6=$IPV6_ENABLED"
    else
        rm -f "$tmp"
        log "配置无变化：profile=$PROFILE_NAME SSID=$SSID LAN=$LAN_CIDR"
    fi
    RENDER_CHANGED="$changed"
}

cmd_network() {
    get_network || exit 1
    echo "Wi-Fi接口       : $IFACE"
    echo "NetworkManager  : $CONNECTION"
    echo "SSID            : $SSID"
    echo "IPv4地址        : $IP_CIDR"
    echo "局域网网段      : $LAN_CIDR"
    echo "默认网关        : $GATEWAY"
    echo "DNS             : $DNS_SERVER"
    echo "IPv6默认路由    : $(ip -6 route show default dev "$IFACE" 2>/dev/null | head -n1 || true)"
    if load_profile; then
        echo "匹配配置        : $PROFILE_NAME ($PROFILE_FILE)"
        echo "代理服务器      : ${PROXY_SERVER}:${PROXY_PORT} (${PROXY_TYPE})"
    else
        echo "匹配配置        : 无（当前网络未配置代理）"
    fi
}

cmd_apply() {
    mkdir -p /run/lock
    exec 9>/run/lock/mihomo-jingos.lock
    flock -x 9

    if ! get_network; then
        log "Wi-Fi未就绪，停止 Mihomo 并恢复系统DNS"
        systemctl stop "$SERVICE" 2>/dev/null || true
        resolvectl revert "$IFACE" 2>/dev/null || true
        return 0
    fi

    if ! load_profile; then
        log "SSID '$SSID' 未匹配任何启用配置；停止 Mihomo，恢复 DHCP DNS"
        systemctl stop "$SERVICE" 2>/dev/null || true
        resolvectl revert "$IFACE" 2>/dev/null || true
        resolvectl flush-caches 2>/dev/null || true
        return 0
    fi

    if ! validate_profile; then
        systemctl stop "$SERVICE" 2>/dev/null || true
        resolvectl revert "$IFACE" 2>/dev/null || true
        return 1
    fi

    if ! proxy_reachable; then
        log "代理不可达：${PROXY_SERVER}:${PROXY_PORT}；停止 TUN 并恢复系统DNS"
        systemctl stop "$SERVICE" 2>/dev/null || true
        resolvectl revert "$IFACE" 2>/dev/null || true
        resolvectl flush-caches 2>/dev/null || true
        return 0
    fi

    if ! render_config; then
        systemctl stop "$SERVICE" 2>/dev/null || true
        resolvectl revert "$IFACE" 2>/dev/null || true
        return 1
    fi

    if systemctl is-active --quiet "$SERVICE"; then
        if [[ "$RENDER_CHANGED" == "1" ]]; then
            log "网络参数或代理配置变化，重启 Mihomo"
            systemctl restart "$SERVICE"
        else
            cmd_dns_on
        fi
    else
        log "启动 Mihomo 服务"
        systemctl start "$SERVICE"
    fi
}

cmd_service_run() {
    local mihomo_pid i dns_ready=0
    if ! get_network; then
        log "开机时 Wi-Fi 尚未就绪；等待 NetworkManager 后续 up 事件启动"
        return 0
    fi
    if ! load_profile; then
        log "SSID '$SSID' 未匹配启用配置；暂不启动代理，等待网络配置"
        return 0
    fi
    validate_profile || return 1
    if ! proxy_reachable; then
        log "上游代理不可达：${PROXY_SERVER}:${PROXY_PORT}；暂不启动 TUN"
        return 0
    fi
    render_config || return 1

    log "启动 Mihomo：profile=$PROFILE_NAME SSID=$SSID proxy=${PROXY_SERVER}:${PROXY_PORT}"
    "$BIN" -d "$BASE" -f "$CFG" &
    mihomo_pid=$!

    for i in $(seq 1 15); do
        if ! kill -0 "$mihomo_pid" 2>/dev/null; then
            wait "$mihomo_pid"
            return $?
        fi
        if ss -lntup 2>/dev/null | grep -q '127.0.0.1:53'; then
            resolvectl dns "$IFACE" 127.0.0.1 || true
            resolvectl domain "$IFACE" '~.' || true
            resolvectl flush-caches || true
            log "Mihomo DNS已就绪，系统DNS指向127.0.0.1"
            dns_ready=1
            break
        fi
        sleep 1
    done
    if (( dns_ready == 0 )); then
        log "Mihomo启动后未能监听127.0.0.1:53，终止服务以避免DNS状态不一致"
        kill -TERM "$mihomo_pid" 2>/dev/null || true
        wait "$mihomo_pid" || true
        return 1
    fi
    wait "$mihomo_pid"
}

cmd_dns_on() {
    local i
    for i in $(seq 1 15); do
        if ss -lntup 2>/dev/null | grep -q '127.0.0.1:53'; then
            resolvectl dns "$IFACE" 127.0.0.1 || true
            resolvectl domain "$IFACE" '~.' || true
            resolvectl flush-caches || true
            log "系统DNS已指向 Mihomo 127.0.0.1"
            return 0
        fi
        sleep 1
    done
    log "警告：未检测到 Mihomo DNS 监听，未修改系统DNS"
    return 0
}

cmd_dns_off() {
    resolvectl revert "$IFACE" 2>/dev/null || true
    resolvectl flush-caches 2>/dev/null || true
    log "已撤销 Mihomo DNS 设置，恢复 NetworkManager/DHCP DNS"
}

cmd_status() {
    echo '========== 服务 =========='
    systemctl is-enabled "$SERVICE" 2>/dev/null || true
    systemctl is-active "$SERVICE" 2>/dev/null || true
    echo '========== 网络 =========='
    cmd_network || true
    echo '========== TUN =========='
    ip -br addr show mihomo 2>/dev/null || true
    echo '========== 外网路由 =========='
    ip route get 8.8.8.8 2>/dev/null || true
    echo '========== DNS =========='
    resolvectl status "$IFACE" 2>/dev/null || true
}

cmd_test() {
    get_network || exit 1
    load_profile || { log "当前 SSID 未配置代理"; exit 1; }
    validate_profile || exit 1
    proxy_reachable || { log "代理不可达：${PROXY_SERVER}:${PROXY_PORT}"; exit 1; }
    render_config
    echo '========== Mihomo配置 =========='
    cat "$BASE/logs/config-test.log"
    echo '========== 上游代理 TCP =========='
    echo "PASS ${PROXY_SERVER}:${PROXY_PORT}"
    echo '========== 服务状态 =========='
    systemctl is-active "$SERVICE" || true
    echo '========== IPv4路由 =========='
    ip route get 8.8.8.8 || true
    echo '========== IPv6路由（如有） =========='
    ip -6 route get 2606:4700:4700::1111 2>/dev/null || true
    if [[ "$(systemctl is-active "$SERVICE" 2>/dev/null || true)" == "active" ]]; then
        echo '========== DNS解析 =========='
        getent ahostsv4 www.google.com | head -n 6 || true
    fi
}

case "${1:-status}" in
    network) cmd_network ;;
    apply|start) cmd_apply ;;
    service-run) cmd_service_run ;;
    stop) systemctl stop "$SERVICE"; cmd_dns_off ;;
    restart) cmd_apply; if systemctl is-active --quiet "$SERVICE"; then systemctl restart "$SERVICE"; fi ;;
    enable) systemctl enable "$SERVICE"; cmd_apply ;;
    disable) systemctl disable --now "$SERVICE"; cmd_dns_off ;;
    status) cmd_status ;;
    test) cmd_test ;;
    dns-off) cmd_dns_off ;;
    logs) journalctl -u "$SERVICE" -f ;;
    *) echo "用法：mihomoctl {network|apply|start|stop|restart|enable|disable|status|test|logs}"; exit 2 ;;
esac
MIHOMOCTL

chmod 755 "$SCRIPT_DIR/mihomoctl"

sudo install -o root -g root -m 755 "$SCRIPT_DIR/mihomoctl" /usr/local/sbin/mihomoctl
sudo ln -sf /usr/local/sbin/mihomoctl /usr/local/bin/mihomoctl

sudo tee /etc/systemd/system/mihomo-jingos.service >/dev/null <<'UNIT'
[Unit]
Description=Mihomo TUN Network Manager for JingOS
Wants=network-online.target
After=NetworkManager.service systemd-resolved.service network-online.target

[Service]
Type=simple
User=root
Environment=HOME=/home/stephen
WorkingDirectory=/home/stephen/Applications/mihomo
ExecStart=/usr/local/sbin/mihomoctl service-run
ExecStopPost=/usr/local/sbin/mihomoctl dns-off
Restart=on-failure
RestartSec=5
TimeoutStartSec=45
TimeoutStopSec=20
KillMode=control-group

[Install]
WantedBy=multi-user.target
UNIT

sudo tee /etc/NetworkManager/dispatcher.d/90-mihomo-jingos >/dev/null <<'DISPATCHER'
#!/usr/bin/env bash
set -u
IFACE="${1:-}"
ACTION="${2:-}"
[[ "$IFACE" == "wlan0" ]] || exit 0

# A disabled service must not be restarted by Wi-Fi events.
systemctl is-enabled --quiet mihomo-jingos.service || exit 0

case "$ACTION" in
    up|dhcp4-change|dhcp6-change)
        sleep 2
        /usr/local/sbin/mihomoctl apply >> /var/log/mihomo-jingos-network.log 2>&1
        ;;
    down)
        systemctl stop mihomo-jingos.service
        ;;
esac
exit 0
DISPATCHER
sudo chown root:root /etc/NetworkManager/dispatcher.d/90-mihomo-jingos
sudo chmod 700 /etc/NetworkManager/dispatcher.d/90-mihomo-jingos

sudo systemctl stop mihomo-jingos.service 2>/dev/null || true
# Stop the previously manually-launched instance before handing ownership to systemd.
sudo pkill -TERM -f '^/home/stephen/Applications/mihomo/bin/mihomo ' 2>/dev/null || true
sleep 2
sudo rm -f /run/mihomo.pid
sudo resolvectl revert wlan0 2>/dev/null || true
sudo resolvectl flush-caches 2>/dev/null || true

sudo systemctl daemon-reload
sudo systemctl enable mihomo-jingos.service
if systemctl list-unit-files --no-legend 2>/dev/null | awk '{print $1}' | grep -qx 'NetworkManager-dispatcher.service'; then
    sudo systemctl start NetworkManager-dispatcher.service 2>/dev/null || true
else
    echo '警告：未发现 NetworkManager-dispatcher.service，Wi-Fi 自动切换钩子需要后续检查。'
fi

# Show the detected Wi-Fi and profile before applying.
echo
echo '========== 当前网络识别 =========='
sudo /usr/local/sbin/mihomoctl network || true

echo
echo '========== 启动 Mihomo 网络管理 =========='
sudo /usr/local/sbin/mihomoctl apply || true

sleep 3
echo
echo '========== 最终状态 =========='
sudo /usr/local/sbin/mihomoctl status || true

echo
echo '安装脚本执行完毕。请检查上面的 SSID、代理地址、服务状态和路由。'