#!/usr/bin/env bash
set -Eeuo pipefail

INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications/installers}"
LOG_DIR="$INSTALL_DIR/logs"
mkdir -p "$LOG_DIR" "$HOME/Applications"

LOG_FILE="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG_FILE") 2>&1

WITH_MIHOMO=0
for arg in "$@"; do
  case "$arg" in
    --with-mihomo) WITH_MIHOMO=1 ;;
    -h|--help)
      cat <<'EOF'
Usage:
  bash install-jingpad.sh
  bash install-jingpad.sh --with-mihomo

Default installs SSH, Node/npm AI CLIs, ChatGPT, Antigravity,
VS Code and Sunlogin. --with-mihomo additionally offers to run
the supplied jingpad-mihomo-manager-install.sh after showing
its SHA256 and first 100 lines.
EOF
      exit 0
      ;;
    *) echo "[ERROR] Unknown argument: $arg"; exit 2 ;;
  esac
done

log() { printf '\n[%s] %s\n' "$(date '+%F %T')" "$*"; }
warn() { printf '\n[WARN] %s\n' "$*" >&2; }
die() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

log "JingPad / JingOS ARM64 deployment started"
log "Install directory: $INSTALL_DIR"
log "Log file: $LOG_FILE"

[[ "$(dpkg --print-architecture)" == "arm64" ]] || die "This installer is intended for ARM64 JingOS."
[[ "$(uname -m)" == "aarch64" ]] || die "Expected aarch64 kernel architecture."

OS_ID="$(. /etc/os-release; echo "${ID:-unknown}")"
OS_VERSION="$(. /etc/os-release; echo "${VERSION_ID:-unknown}")"
log "Detected: ID=$OS_ID VERSION_ID=$OS_VERSION ARCH=$(dpkg --print-architecture) GLIBC=$(getconf GNU_LIBC_VERSION 2>/dev/null || true)"

require_asset() {
  [[ -f "$INSTALL_DIR/$1" ]] || die "Missing asset: $INSTALL_DIR/$1"
}

require_asset "Antigravity.tar.gz"
require_asset "awesun_16.8.0.34767_arm64.deb"
require_asset "chatgpt_arm64.deb"
require_asset "code_1.148.0-1795525917_arm64.deb"
require_asset "node-v22.23.5-linux-arm64.tar.xz"
if (( WITH_MIHOMO )); then
  require_asset "jingpad-mihomo-manager-install.sh"
fi

log "Requesting sudo credentials"
sudo -v

log "Refreshing APT indexes (failure is non-fatal here; package install will report missing dependencies)"
if ! sudo apt-get update; then
  warn "apt-get update failed. Continuing with existing package indexes."
fi

# 1. SSH Server
log "1/8 - OpenSSH Server"
if ! dpkg-query -W -f='${db:Status-Status}' openssh-server 2>/dev/null | grep -qx installed; then
  sudo apt-get install -y openssh-server
fi
sudo systemctl unmask ssh.service >/dev/null 2>&1 || true
sudo ssh-keygen -A
sudo /usr/sbin/sshd -t
sudo systemctl enable --now ssh.service
systemctl is-active ssh.service || die "SSH service is not active."
log "SSH enabled on the distro default port. No sshd_config authentication or port settings were changed."

# 2. Node.js 22.23.5 + npm prefix
log "2/8 - Node.js 22.23.5 ARM64"
NODE_ROOT="$HOME/Applications/nodejs"
NODE_DIR="$NODE_ROOT/node-v22.23.5-linux-arm64"
mkdir -p "$NODE_ROOT"

if [[ ! -x "$NODE_DIR/bin/node" ]]; then
  tar -xJf "$INSTALL_DIR/node-v22.23.5-linux-arm64.tar.xz" -C "$NODE_ROOT"
fi
[[ -x "$NODE_DIR/bin/node" ]] || die "Node.js archive did not produce $NODE_DIR/bin/node"

export PATH="$NODE_DIR/bin:$HOME/.npm-global/bin:$HOME/.local/bin:$PATH"
mkdir -p "$HOME/.npm-global" "$HOME/.local/bin"
npm config set prefix "$HOME/.npm-global"

BASHRC_LINE='export PATH="$HOME/Applications/nodejs/node-v22.23.5-linux-arm64/bin:$HOME/.npm-global/bin:$HOME/.local/bin:$PATH"'
grep -qxF "$BASHRC_LINE" "$HOME/.bashrc" 2>/dev/null || echo "$BASHRC_LINE" >> "$HOME/.bashrc"

log "Node: $(node -v); npm: $(npm -v); npm prefix: $(npm config get prefix)"

if [[ -n "${NPM_PROXY_URL:-}" ]]; then
  export npm_config_proxy="$NPM_PROXY_URL"
  export npm_config_https_proxy="$NPM_PROXY_URL"
  log "npm proxy configured from NPM_PROXY_URL"
fi

# 3. VS Code
log "3/8 - VS Code ARM64"
CODE_ARCH="$(dpkg-deb -f "$INSTALL_DIR/code_1.148.0-1795525917_arm64.deb" Architecture)"
[[ "$CODE_ARCH" == "arm64" ]] || die "VS Code package architecture is $CODE_ARCH, expected arm64."
sudo apt-get install -y "$INSTALL_DIR/code_1.148.0-1795525917_arm64.deb"

# 4. ChatGPT desktop extraction
log "4/8 - ChatGPT desktop"
CHATGPT_ARCH="$(dpkg-deb -f "$INSTALL_DIR/chatgpt_arm64.deb" Architecture)"
[[ "$CHATGPT_ARCH" == "arm64" ]] || die "ChatGPT package architecture is $CHATGPT_ARCH, expected arm64."

CHATGPT_ROOT="$HOME/Applications/chatgpt-test"
CHATGPT_EXTRACT="$CHATGPT_ROOT/extracted"
CHATGPT_APP="$CHATGPT_EXTRACT/usr/lib/chatgpt/ChatGPT"
mkdir -p "$CHATGPT_EXTRACT"
dpkg-deb -x "$INSTALL_DIR/chatgpt_arm64.deb" "$CHATGPT_EXTRACT"
[[ -x "$CHATGPT_APP" ]] || die "ChatGPT executable missing: $CHATGPT_APP"

# 5. Antigravity desktop extraction
log "5/8 - Antigravity desktop"
ANTIGRAVITY_APP="$HOME/Applications/Antigravity-arm64/antigravity"
if [[ ! -x "$ANTIGRAVITY_APP" ]]; then
  tar -xzf "$INSTALL_DIR/Antigravity.tar.gz" -C "$HOME/Applications"
fi

if [[ ! -x "$ANTIGRAVITY_APP" ]]; then
  ANTIGRAVITY_APP="$(find "$HOME/Applications/Antigravity-arm64" -type f -name antigravity -perm /111 -print -quit 2>/dev/null || true)"
fi
if [[ -z "$ANTIGRAVITY_APP" || ! -x "$ANTIGRAVITY_APP" ]]; then
  die "Could not locate executable Antigravity under ~/Applications/Antigravity-arm64."
fi

# 6. Launchers and JingOS application registration
log "6/8 - Desktop launchers and system application entries"
APP_BIN="$HOME/Applications/bin"
USER_APPS="$HOME/.local/share/applications"
SYSTEM_APPS="/usr/share/applications"
mkdir -p "$APP_BIN" "$USER_APPS" "$HOME/.config"

ENV_FILE="$HOME/.config/jingos-apps.env"
if [[ ! -f "$ENV_FILE" ]]; then
  cat > "$ENV_FILE" <<'EOF'
# Local Mihomo mixed-port. Edit if your local proxy port changes.
JINGOS_APP_PROXY_URL=http://127.0.0.1:7890
EOF
fi

cat > "$APP_BIN/launch-chatgpt.sh" <<'EOF'
#!/usr/bin/env bash
APP="$HOME/Applications/chatgpt-test/extracted/usr/lib/chatgpt/ChatGPT"
LOG="$HOME/chatgpt-launch.log"
exec >> "$LOG" 2>&1
echo
echo "===== ChatGPT launch $(date) ====="
[[ -x "$APP" ]] || { echo "[ERROR] Missing: $APP"; exit 127; }

JINGOS_APP_PROXY_URL="http://127.0.0.1:7890"
[[ -f "$HOME/.config/jingos-apps.env" ]] && source "$HOME/.config/jingos-apps.env"
PROXY_URL="${JINGOS_APP_PROXY_URL:-http://127.0.0.1:7890}"
AUTHORITY="${PROXY_URL#*://}"
PROXY_HOST="${AUTHORITY%%:*}"
PROXY_PORT="${AUTHORITY##*:}"

ARGS=(--disable-gpu --disable-gpu-compositing --ozone-platform=x11)
if timeout 3 bash -c "echo > /dev/tcp/${PROXY_HOST}/${PROXY_PORT}" 2>/dev/null; then
  export http_proxy="$PROXY_URL" https_proxy="$PROXY_URL"
  export HTTP_PROXY="$PROXY_URL" HTTPS_PROXY="$PROXY_URL"
  export NO_PROXY="localhost,127.0.0.1,::1"
  export no_proxy="$NO_PROXY"
  ARGS+=(--proxy-server="$PROXY_URL")
else
  unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY
  echo "[ChatGPT] Local proxy unavailable; trying direct/TUN."
fi
exec "$APP" "${ARGS[@]}" "$@"
EOF

APP_Q=""
printf -v APP_Q '%q' "$ANTIGRAVITY_APP"
cat > "$APP_BIN/launch-antigravity.sh" <<EOF
#!/usr/bin/env bash
APP=$APP_Q
[[ -x "\$APP" ]] || { echo "[ERROR] Missing Antigravity: \$APP"; exit 127; }

JINGOS_APP_PROXY_URL="http://127.0.0.1:7890"
[[ -f "\$HOME/.config/jingos-apps.env" ]] && source "\$HOME/.config/jingos-apps.env"
PROXY_URL="\${JINGOS_APP_PROXY_URL:-http://127.0.0.1:7890}"
AUTHORITY="\${PROXY_URL#*://}"
PROXY_HOST="\${AUTHORITY%%:*}"
PROXY_PORT="\${AUTHORITY##*:}"

ARGS=(--disable-gpu --disable-gpu-compositing --ozone-platform=x11)
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY
if timeout 3 bash -c "echo > /dev/tcp/\${PROXY_HOST}/\${PROXY_PORT}" >/dev/null 2>&1; then
  export http_proxy="\$PROXY_URL" https_proxy="\$PROXY_URL"
  export HTTP_PROXY="\$PROXY_URL" HTTPS_PROXY="\$PROXY_URL"
  ARGS+=(--proxy-server="\$PROXY_URL")
fi
exec "\$APP" "\${ARGS[@]}" "\$@"
EOF

chmod +x "$APP_BIN/launch-chatgpt.sh" "$APP_BIN/launch-antigravity.sh"

cat > "$USER_APPS/chatgpt.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=ChatGPT
GenericName=AI Assistant
Comment=OpenAI ChatGPT Desktop
Exec=$APP_BIN/launch-chatgpt.sh %U
Icon=applications-internet
Terminal=false
Categories=Network;Utility;
StartupNotify=true
EOF

cat > "$USER_APPS/antigravity.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Antigravity
Comment=Google AI Coding IDE
Exec=$APP_BIN/launch-antigravity.sh %U
Icon=applications-development
Terminal=false
Categories=Development;IDE;
StartupNotify=true
EOF

sudo install -m 0644 "$USER_APPS/chatgpt.desktop" "$SYSTEM_APPS/chatgpt.desktop"
sudo install -m 0644 "$USER_APPS/antigravity.desktop" "$SYSTEM_APPS/antigravity.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  sudo update-desktop-database "$SYSTEM_APPS" || true
else
  warn "update-desktop-database is not installed; kbuildsycoca5 will be used if available."
fi
if command -v kbuildsycoca5 >/dev/null 2>&1; then
  kbuildsycoca5 --noincremental || true
fi

# 7. Sunlogin
log "7/8 - Sunlogin 16.8.0.34767 ARM64"
AWESUN_ARCH="$(dpkg-deb -f "$INSTALL_DIR/awesun_16.8.0.34767_arm64.deb" Architecture)"
[[ "$AWESUN_ARCH" == "arm64" ]] || die "Sunlogin package architecture is $AWESUN_ARCH, expected arm64."
sudo apt-get install -y "$INSTALL_DIR/awesun_16.8.0.34767_arm64.deb"
sudo systemctl daemon-reload

if systemctl list-unit-files --type=service | grep -q '^runawesun.service'; then
  sudo systemctl enable --now runawesun.service
else
  die "runawesun.service was not created by the package."
fi

cat > "$APP_BIN/awesun-gui" <<'EOF'
#!/usr/bin/env bash
unset LD_LIBRARY_PATH
export GDK_BACKEND=x11
exec /usr/local/awesun/awesun "$@"
EOF
chmod +x "$APP_BIN/awesun-gui"

if [[ -f "$SYSTEM_APPS/awesun.desktop" ]]; then
  cp "$SYSTEM_APPS/awesun.desktop" "$USER_APPS/awesun.desktop"
  sed -i "s|^Exec=.*|Exec=$APP_BIN/awesun-gui|" "$USER_APPS/awesun.desktop"
fi

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/awesun.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=AweSun
Exec=$APP_BIN/awesun-gui --cmd=autorun
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

# Optional Mihomo manager
if (( WITH_MIHOMO )); then
  log "Optional Mihomo manager requested"
  MIHOMO_SCRIPT="$INSTALL_DIR/jingpad-mihomo-manager-install.sh"
  echo "SHA256:"
  sha256sum "$MIHOMO_SCRIPT"
  echo
  echo "First 100 lines of the supplied manager installer:"
  sed -n '1,100p' "$MIHOMO_SCRIPT"
  echo
  warn "This script may change routes and DNS. Verify current Wi-Fi subnet and SSH exclusion before proceeding."
  read -r -p "Run jingpad-mihomo-manager-install.sh now? Type y to continue: " ANSWER
  if [[ "$ANSWER" =~ ^[Yy]$ ]]; then
    bash "$MIHOMO_SCRIPT"
    log "Mihomo manager script finished."
    if systemctl list-unit-files --type=service | grep -q '^mihomo-jingos.service'; then
      systemctl is-active mihomo-jingos.service || warn "mihomo-jingos.service is not active."
    else
      warn "mihomo-jingos.service was not found; inspect the manager script's service name."
    fi
  else
    warn "Mihomo manager execution skipped by user."
  fi
fi

# 8. AI CLIs
log "8/8 - AI command-line tools"
export PATH="$NODE_DIR/bin:$HOME/.npm-global/bin:$HOME/.local/bin:$PATH"

npm install -g @openai/codex@latest
npm install -g @google/gemini-cli@latest
npm install -g @anthropic-ai/claude-code@latest --include=optional --fetch-retries=5

if ! command -v agy >/dev/null 2>&1; then
  curl -fsSL https://antigravity.google/cli/install.sh | bash
fi

grep -qxF 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc" 2>/dev/null \
  || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"

log "Installed CLI versions"
for cmd in codex gemini claude agy; do
  if command -v "$cmd" >/dev/null 2>&1; then
    "$cmd" --version || warn "$cmd --version returned non-zero."
  else
    warn "$cmd command not found in PATH."
  fi
done

log "Installation finished."
log "Log: $LOG_FILE"
log "Next: log out/in or reboot for desktop/autostart verification."
log "Important: Sunlogin incoming remote control is not fixed by this installer."