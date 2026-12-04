---
name: jingpad-vnc-ssh-access
description: Establishes secure Windows-to-JingPad TigerVNC access over SSH, including LAN connections and ASUS router SSH port forwarding. Use when configuring remote access, SSH tunnels, DDNS, or router forwarding for the JingPad VNC desktop. Never expose VNC port 5901 directly.
---

# JingPad VNC SSH Access

Use this skill to connect Windows TigerVNC Viewer to the JingPad's loopback-only TigerVNC server.

## Security model

The JingPad TigerVNC server should listen only on loopback:

```text
127.0.0.1:5901
```

Remote clients reach it through an SSH local-forward tunnel. The VNC server is not directly exposed to LAN or Internet.

Never forward WAN TCP 5901 to JingPad.

## LAN or directly reachable address

Windows PowerShell:

```powershell
ssh -N -L 5901:127.0.0.1:5901 stephen@JingPad_IP
```

Keep the PowerShell process open.

TigerVNC Viewer target:

```text
127.0.0.1:5901
```

If local port 5901 is occupied:

```powershell
ssh -N -L 15901:127.0.0.1:5901 stephen@JingPad_IP
```

Then connect Viewer to `127.0.0.1:15901`.

## ASUS router WAN access

Only configure when the user confirms:
- JingPad is connected to the router being configured;
- JingPad LAN IP is correct and stable;
- router has a reachable public IPv4 endpoint or another valid inbound path;
- SSH server is enabled and reachable on JingPad.

Recommended router rule:

| Field | Value |
|---|---|
| Rule name | JingPad-SSH |
| Protocol | TCP |
| WAN/external port | 22222 |
| LAN/internal host | Confirmed JingPad LAN IP |
| LAN/internal port | 22 |

Do not create a WAN rule for TCP 5901.

Windows PowerShell:

```powershell
ssh -p 22222 -N -L 5901:127.0.0.1:5901 stephen@DDNS_HOSTNAME
```

Viewer remains connected to `127.0.0.1:5901`.

Test from an external network:

```powershell
Test-NetConnection DDNS_HOSTNAME -Port 22222
```

A successful TCP test confirms reachability to the port, not successful SSH authentication or VNC operation. Test the SSH handshake and VNC connection separately.

## SSH hardening

- Prefer SSH public-key authentication for WAN access.
- Verify key login before disabling password login.
- Verify host keys; do not blindly accept an unexpected changed host key.
- Do not copy private keys into project folders or reports.
- Do not expose the VNC password in command-line arguments.
- Keep VNC `-localhost yes`.

## NAT and DDNS caveats

If router WAN address is private or behind upstream NAT/CGNAT, configuring a port forward on the ASUS router alone may not make the service reachable from the Internet.

Confirm the WAN topology. Alternatives may include upstream router forwarding, public IPv6 with firewall rules, relay/FRP, or Tailscale. Do not claim public reachability until tested from outside the LAN.

## Disconnect behavior

Closing TigerVNC Viewer or the SSH tunnel should not stop the TigerVNC server process. Reconnect by creating a new SSH tunnel if the VNC session remains running.

Stop the VNC session on JingPad with:

```bash
tigervncserver -kill :1
```
