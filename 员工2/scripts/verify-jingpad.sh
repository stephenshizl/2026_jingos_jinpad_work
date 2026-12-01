#!/usr/bin/env bash
set +e

section() { echo; echo "========== $* =========="; }

section "System"
uname -m
uname -r
dpkg --print-architecture
getconf GNU_LIBC_VERSION

section "SSH"
systemctl is-active ssh.service
systemctl is-enabled ssh.service
sudo ss -lntp 2>/dev/null | grep ':22' || true

section "Node and AI CLI"
node -v 2>&1
npm -v 2>&1
npm config get prefix 2>&1
for cmd in codex gemini claude agy; do
  command -v "$cmd" 2>/dev/null
  "$cmd" --version 2>&1 | head -2
done

section "Desktop applications"
ls -lh \
  "$HOME/Applications/Antigravity-arm64/antigravity" \
  "$HOME/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT" \
  /usr/share/applications/antigravity.desktop \
  /usr/share/applications/chatgpt.desktop \
  /usr/share/applications/code.desktop 2>/dev/null

section "VS Code"
dpkg-query -W -f='${Status} ${Version} ${Architecture}\n' code 2>/dev/null
code --version 2>&1 | head -3

section "Sunlogin"
dpkg-query -W -f='${Status} ${Version} ${Architecture}\n' awesun 2>/dev/null
systemctl is-active runawesun.service
systemctl is-enabled runawesun.service
pgrep -af 'awesun_daemon|awesun --mod=service|/usr/local/awesun/awesun' || true
grep '^Exec=' "$HOME/.config/autostart/awesun.desktop" 2>/dev/null

section "Mihomo"
systemctl is-active mihomo-jingos.service
systemctl is-enabled mihomo-jingos.service
ss -lntup 2>/dev/null | grep -E ':(7890|53)\b' || true
ip rule show
ip route show table 2022

section "Network"
ip -br addr
ip route
resolvectl status wlan0 2>/dev/null

echo
echo "Verification report completed. GUI behavior and Sunlogin incoming control must be tested from another device."