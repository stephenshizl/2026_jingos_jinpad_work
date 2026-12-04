---
name: jingpad-vnc-troubleshooting
description: Diagnoses TigerVNC, XFCE, terminal, display, and SSH tunnel problems on JingPad T7510 JingOS ARM64. Use when VNC fails to start, Viewer cannot connect, XFCE components fail, or the remote desktop behaves incorrectly. Preserve the original Wayland desktop.
---

# JingPad VNC Troubleshooting

Diagnose the independent TigerVNC `:1` XFCE desktop without disturbing the original JingOS Plasma Mobile Wayland session.

## Safety rules

- Do not restart `simplelogin.service` as a first-line VNC fix.
- Do not edit `/usr/bin/simplelogin.sh`.
- Do not change the default Wayland session.
- Do not create autostart services.
- Do not open TCP 5901 to LAN/WAN.
- Do not delete `.Xauthority` or `~/.vnc` without a specific diagnosis.
- Gather logs and process state before changing anything.

## First-pass diagnostics

Run as user `stephen`:

```bash
echo "=== sessions ==="
tigervncserver -list

echo "=== listener ==="
ss -lntp | grep 5901 || true

echo "=== processes ==="
pgrep -af 'Xtigervnc|xfce4-session|xfce4-panel|xfwm4|dbus-daemon' || true

echo "=== files ==="
ls -l ~/.vnc/passwd ~/.vnc/Xvnc-session ~/.Xauthority 2>&1

echo "=== log ==="
tail -n 100 ~/.vnc/JingOS:1.log
```

## Viewer cannot connect

Check:
1. Is display `:1` listed?
2. Is TCP 5901 listening?
3. Is the listener loopback-only?
4. Is the SSH tunnel still running on Windows?
5. Does Viewer target the Windows loopback endpoint (`127.0.0.1:5901`)?
6. Is the control password being used rather than the view-only password?

Do not fix connection failures by opening VNC to all interfaces.

## VNC server fails to start

Inspect:

```bash
tail -n 150 ~/.vnc/JingOS:1.log
tigervncserver -list
pgrep -af Xtigervnc
ss -lntp | grep 5901 || true
```

Check Xauthority ownership and session script:

```bash
ls -l ~/.Xauthority ~/.vnc/Xvnc-session ~/.vnc/passwd
cat ~/.vnc/Xvnc-session
```

## XFCE does not appear

Check:

```bash
pgrep -af 'xfce4-session|xfce4-panel|xfwm4|xfdesktop'
command -v startxfce4
command -v dbus-launch
tail -n 150 ~/.vnc/JingOS:1.log
```

Expected session command:

```sh
exec dbus-launch --exit-with-session startxfce4
```

Inspect before replacing the session script.

## XFCE Terminal error

Observed dialog:

```text
Failed to execute default Terminal Emulator.
Input/output error.
```

The user later confirmed the terminal works, but the exact fix was not captured.

Inspect:

```bash
command -v xfce4-terminal
readlink -f /usr/bin/x-terminal-emulator
cat ~/.config/xfce4/helpers.rc 2>/dev/null
```

Direct test:

```bash
DISPLAY=:1 \
XAUTHORITY=/home/stephen/.Xauthority \
xfce4-terminal --disable-server \
  >/tmp/xfce-terminal-test.log 2>&1 &
```

Then:

```bash
cat /tmp/xfce-terminal-test.log
pgrep -af xfce4-terminal
```

## Font spacing

If terminal text appears too widely spaced, set:
- `DejaVu Sans Mono`;
- 10 or 11 pt;
- disable system font inheritance.

Do not confuse font rendering with VNC network latency.

## Stop and recover

Stop only the independent VNC session:

```bash
tigervncserver -kill :1
```

Confirm the original Wayland session remains active:

```bash
loginctl list-sessions
ps -ef | grep -E 'kwin_wayland|startplasma-wayland' | grep -v grep
```

Restart VNC manually only after reviewing the error:

```bash
tigervncserver :1 \
  -localhost yes \
  -SecurityTypes VncAuth \
  -rfbport 5901 \
  -geometry 1280x800 \
  -depth 24 \
  -xstartup /home/stephen/.vnc/Xvnc-session
```
