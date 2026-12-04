# Operations and Diagnostics Reference

## Installed packages

- `tigervnc-standalone-server`
- `tigervnc-common`
- `xfce4`
- `xfce4-session`
- `xfce4-terminal`
- `dbus-x11` (already installed before deployment)

Observed package versions:
- TigerVNC packages: `1.10.1+dfsg-3ubuntu0.20.04.1`
- `xfce4`: `4.14`
- `xfce4-session`: `4.14.2`
- `xfce4-terminal`: `0.8.9.1`

`Xtigervnc -version` printed `Xvnc TigerVNC 1.10.0`.

## VNC password

Interactive setup:

```bash
tigervncpasswd
```

A control password and a view-only password were set.

Password file:

```text
/home/stephen/.vnc/passwd
```

Permissions:

```bash
chmod 600 ~/.vnc/passwd
```

Do not put the password in shell history, documentation, chat, or Git.

## SSH tunnel from Windows

For a directly reachable JingPad:

```powershell
ssh -N -L 5901:127.0.0.1:5901 stephen@JingPad_IP
```

Viewer target:

```text
127.0.0.1:5901
```

If Windows local port 5901 is occupied:

```powershell
ssh -N -L 15901:127.0.0.1:5901 stephen@JingPad_IP
```

Viewer target:

```text
127.0.0.1:15901
```

## ASUS router public access design

Only if the user explicitly wants WAN access and confirms the JingPad LAN address:

```text
Router WAN TCP 22222 -> JingPad_LAN_IP TCP 22
```

Windows:

```powershell
ssh -p 22222 -N -L 5901:127.0.0.1:5901 stephen@DDNS_HOSTNAME
```

Viewer remains `127.0.0.1:5901`.

Never configure WAN TCP 5901 forwarding.

Before claiming WAN access works:
- confirm the router rule;
- confirm SSH is listening on JingPad;
- confirm DDNS points to the current public endpoint;
- test from an external network such as a mobile hotspot;
- account for upstream NAT/CGNAT or private WAN addressing.

## Diagnostics

```bash
tigervncserver -list
ss -lntp | grep 5901
pgrep -af 'Xtigervnc|xfce4-session|xfce4-panel|xfwm4'
tail -n 100 ~/.vnc/JingOS:1.log
ls -l ~/.vnc/passwd ~/.vnc/Xvnc-session ~/.Xauthority
```

## Known issues

### Missing `tigervncpasswd`

Install:

```bash
sudo apt-get install tigervnc-common
```

This was the actual resolution during initial deployment.

### Version query

Use `Xtigervnc -version`. `tigervncserver -version` previously triggered a startup attempt and should not be used for version checking on this installation.

### XFCE terminal startup error

Observed:

```text
Failed to execute default Terminal Emulator.
Input/output error.
```

The user later confirmed the terminal worked, but the exact fix was not captured. If it recurs:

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

### Terminal font

Recommended:
- DejaVu Sans Mono;
- 10 or 11 pt;
- disable “Use system font”;
- configure in XFCE Terminal → Edit → Preferences → Appearance.

Application of this font setting was not confirmed.
