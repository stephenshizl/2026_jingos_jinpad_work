---
name: jingpad-tigervnc-operations
description: Operates the manual TigerVNC and XFCE virtual desktop on JingPad T7510 JingOS ARM64. Use when starting, stopping, checking, configuring, or documenting the JingPad VNC session. Preserve the original JingOS Wayland desktop and never enable autostart unless explicitly requested.
---

# JingPad TigerVNC Operations

Use this skill for the JingPad T7510 / JingOS Ubuntu 20.04 ARM64 TigerVNC virtual desktop.

## Fixed environment

- Linux user: `stephen`
- Architecture: ARM64 / `aarch64`
- OS userspace: Ubuntu 20.04 Focal based JingOS
- Original physical desktop: Plasma Mobile 5.20.5 Wayland
- TigerVNC: Ubuntu Focal ARM64 package 1.10.x
- Observed Xvnc version string: 1.10.0
- Desktop: XFCE 4.14
- Display: `:1`
- RFB port: `5901`
- Geometry: `1280x800`
- Depth: `24`
- Password file: `~/.vnc/passwd`
- Session script: `~/.vnc/Xvnc-session`

## Non-negotiable safety rules

1. Run VNC as normal user `stephen`, never with `sudo`.
2. User explicitly requires manual start and stop. Do not create systemd services, cron jobs, autostart entries, or boot hooks.
3. Do not modify `/usr/bin/simplelogin.sh`, `simplelogin.service`, SDDM/PAM settings, the default Wayland session, KWin, or original JingOS startup.
4. Do not expose TCP 5901 to LAN or WAN. Use `-localhost yes` and SSH tunneling.
5. Do not run broad upgrades such as `apt upgrade` as part of VNC maintenance.
6. Do not delete `~/.Xauthority`, `~/.vnc`, or password files as generic troubleshooting.
7. Inspect existing configuration before overwriting it.
8. Never print, request, or commit VNC passwords or SSH private keys.
9. This is an independent virtual XFCE desktop, not a mirror of the tablet's physical Wayland screen.

## Start

First check whether `:1` is already running:

```bash
tigervncserver -list
```

If it is not running, start it as `stephen`:

```bash
tigervncserver :1 \
  -localhost yes \
  -SecurityTypes VncAuth \
  -rfbport 5901 \
  -geometry 1280x800 \
  -depth 24 \
  -xstartup /home/stephen/.vnc/Xvnc-session
```

Do not start a second copy if display `:1` is already active.

## Verify

```bash
tigervncserver -list
ss -lntp | grep 5901
pgrep -af Xtigervnc
tail -n 80 ~/.vnc/JingOS:1.log
```

The RFB listener must be loopback-only (`127.0.0.1:5901` and/or `::1:5901`). If it listens on `0.0.0.0` or `[::]`, stop and correct it before allowing remote access.

## Stop

```bash
tigervncserver -kill :1
```

Then verify:

```bash
tigervncserver -list
ss -lntp | grep 5901 || true
```

Stopping display `:1` must not stop the original Wayland session.

## Version check

Use:

```bash
Xtigervnc -version
```

Do not use `tigervncserver -version` as the version query on this installed Focal wrapper. It previously entered a startup path rather than returning the expected version output.

## Configuration checks

Inspect before changing:

```bash
ls -ld ~/.vnc
ls -l ~/.vnc/passwd ~/.vnc/Xvnc-session
cat ~/.vnc/Xvnc-session
```

Expected session script:

```sh
#!/bin/sh

unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
unset WAYLAND_DISPLAY

export XDG_SESSION_TYPE=x11

exec dbus-launch --exit-with-session startxfce4
```

If actual content differs, diagnose first. Do not blindly overwrite it.

## Troubleshooting

- Read `~/.vnc/JingOS:1.log`.
- Check `tigervncserver -list`.
- Check process and port state.
- Check `~/.Xauthority` existence and ownership.
- Check `dbus-launch` and `startxfce4`.
- Do not restart the original Simple Login Manager or Wayland session as a VNC troubleshooting shortcut.

See `references/operations-and-diagnostics.md` for detailed commands and known issues.
