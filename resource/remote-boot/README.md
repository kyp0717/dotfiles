# Remote boot and headless GPU access for woodlawn

Remote access runbook for reaching `woodlawn` (Boston GPU host) from
`linden` or a laptop in Connecticut.

## Active setup: Tailscale + OpenSSH + Stencil Tern Remote (headless GPU)

When the primary goal on `woodlawn` is headless GPU work (video rendering,
builds, agent sessions, `rsync`), **skip RDP/Remmina** — SSH + Stencil
Tern Remote avoids desktop login conflicts and saves GPU VRAM.

Verified stack on `woodlawn` (Ubuntu 26.04, wired `eno1` Intel I225-V):

- **Tunnel:** Tailscale (`tailscaled` enabled; handles Verizon dynamic IP
  and NAT behind the CR1000A without router port forwarding).
- **Terminal & persistent sessions:** Stencil Tern Remote
  (`tern-remote.service` user unit enabled + `loginctl enable-linger phage`,
  no `tmux` or `screen` required). Direct UDP `8376` over Tailscale avoids
  Stencil's public relay (`https://my.omp.sh/`), which can return HTTP `429`.
- **Bootstrap & fallback shell / file transfer:** `openssh-server` (`ssh`
  enabled on port `22`) and `rsync`.
- **GNOME Remote Desktop:** disabled (`gnome-remote-desktop` inactive, port
  `3389` closed).

## 0. Prevent dual-NIC ARP conflicts on Ubuntu (woodlawn and linden)

When wired Ethernet (`eno1` on `woodlawn`, `enp12s0` on `linden`) and
Wi-Fi (`wlp8s0`) attach to the same LAN subnet, Linux's default
`arp_ignore = 0` lets Wi-Fi answer ARP for the wired DHCP IP.
NetworkManager's DHCP Address Conflict Detection (ACD) treats that reply
as an IP conflict and drops the wired IPv4 default route (breaking IPv4
while IPv6 stays up).

Install the portable sysctl drop-in tracked at
`resource/remote-boot/90-dual-nic-arp.conf` (`arp_ignore = 1`,
`arp_announce = 2`):

```bash
# Install /etc/sysctl.d/90-dual-nic-arp.conf and reload sysctl (needs sudo).
scripts/sysctl.config.sh

# Verify parity and live kernel values (expect 1 and 2).
scripts/sysctl.config.sh --check
sysctl net.ipv4.conf.all.arp_ignore net.ipv4.conf.all.arp_announce
```

This step is also checked by `scripts/bootstrap.sh --check`.

## 1. Host setup on woodlawn (Boston)

```bash
# Install OpenSSH server and close RDP if unused.
sudo apt update
sudo apt install -y openssh-server
sudo systemctl enable --now ssh
sudo systemctl disable --now gnome-remote-desktop

# Install and join Tailscale (same account as linden / laptop).
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up

# Ensure user services (tern-remote.service) start at boot before desktop login.
loginctl enable-linger phage
```

Verify host readiness on `woodlawn`:

```bash
systemctl is-enabled ssh tailscaled
systemctl --user is-enabled tern-remote.service
systemctl --user is-active tern-remote.service
loginctl show-user phage -p Linger
tailscale status
```

## 2. Client setup on linden or Connecticut laptop

```bash
# Install Tailscale and sign into the same account as woodlawn.
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up

# Find woodlawn's Tailscale IP or MagicDNS name, then pair Tern once over SSH.
tailscale status
tern remote setup phage@<woodlawn-tailscale-ip>
```

### Safe Tern Remote day-to-day usage

- **Switch host:** press `Ctrl+Shift+J` in Tern and pick `woodlawn`.
- **Start an isolated remote session:** choose `New session on host…` (or
  press `Esc` if prompted to attach to `woodlawn`'s local desktop window)
  so remote work does not share a live desktop window.
- **Disconnect without killing host programs:** always open Command Palette
  (`Ctrl+Shift+P`) -> `Disconnect from host…` (or switch back to local with
  `Ctrl+Shift+J`). Never close a shared remote tab/window to disconnect —
  closing a shared window sends `SIGHUP` to the host PTY.
- **File transfer:** use Tern's Files pane (`tern download` / `tern upload`)
  or `rsync` over Tailscale.
- **Diagnostics:** `tern remote doctor phage@<woodlawn-tailscale-ip>` from
  the client, `tern remote doctor --host` on `woodlawn`.

## 3. Power, sleep, and cold-wake rules (chosen: 15 A Wi-Fi smart plug on Verizon CR1000A)

The stock Verizon CR1000A has no built-in VPN server, no Wake-on-LAN UI,
and no static ARP table (forwarding UDP 9 fails minutes after shutdown once
the ARP entry expires). Neither SSH, Tailscale, nor Tern Remote can wake a
powered-off PC.

Chosen design (keeping Verizon CR1000A, shutting `woodlawn` down when idle):

1. **Wi-Fi smart plug (15 A / 1800 W rated, e.g. Kasa/Tapo — not a 10 A
   lamp plug):** Pair to the CR1000A Wi-Fi via its phone app and plug
   `woodlawn`'s PSU power cord into it.
2. **Cold boot from Connecticut:** Toggle the smart plug OFF, wait 10 s,
   then toggle ON. BIOS `Restore AC Power Loss: Power On` boots `woodlawn`
   straight into `ssh`, `tailscaled`, and `tern-remote.service`
   (`Linger=yes`) within ~60 s with zero local desktop login.
3. **Clean shutdown (critical):** Always run `sudo shutdown -h now` inside
   Tern, wait 30 s for disks to sync and fans to stop, then turn the smart
   plug OFF (never cut plug power while Ubuntu is running).
4. **Prevent mid-render sleep:** GNOME desktop auto-suspend is disabled
   (`sleep-inactive-ac-type = 'nothing'`). For unattended smart-plug boots
   sitting at the GDM login screen, also run once on `woodlawn`:
   ```bash
   sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
   ```
5. **Networking note (Powerline vs Wi-Fi):** Powerline Ethernet on `eno1`
   benchmarked at `8.3 Mbps` (`100 Mbps` downshift + heavy `XOFF` pause
   frame storm) while `wlp8s0` Wi-Fi benchmarked at `118 Mbps` (14x
   faster). Because the smart plug does not use Wake-on-LAN, unplug
   Powerline Ethernet and run `woodlawn` on Wi-Fi unless a direct Cat6
   cable to the router is used.
6. **Alternative (cloud GPU rental):** For occasional Connecticut renders,
   renting an RTX 5070/5070 Ti/5090 on Vast.ai or RunPod (~$0.15/hr for
   5070, ~$0.45–$0.61/hr for 5090; see Gix Discovery `#7`) avoids home
   power/network upkeep entirely.
7. **Future router-native Wake-on-LAN option:** Replacing the CR1000A with
   an ASUS RT-AX68U (built-in WireGuard + router WoL) or adding an
   always-on LAN Tailscale proxy enables software Wake-on-LAN over wired
   `eno1`.

## 4. BIOS and Ubuntu Wake-on-LAN on woodlawn (already configured)

BIOS (`F2` or `Del` at boot), under `Advanced > APM Configuration`:

- `Power On By PCI-E`: `Enabled`
- `ErP`: `Disabled` (ErP cuts standby power to the NIC)
- `Restore AC Power Loss`: `Power On`

In Ubuntu (`eno1`, NetworkManager profile `netplan-eno1`):

```bash
sudo nmcli c mod "netplan-eno1" 802-3-ethernet.wake-on-lan magic
sudo nmcli c up "netplan-eno1"

# Verify NIC wake flag (want "Supports Wake-on: g" and "Wake-on: g").
sudo ethtool eno1 | grep -i wake

# Verify OS and ACPI PCIe root-port wake state (expect "enabled" and GPP7 "*enabled").
cat /sys/class/net/eno1/device/power/wakeup
grep GPP7 /proc/acpi/wakeup
```

## 5. Optional fallback: GNOME Remote Desktop (Ubuntu 26.04 notes)

Not needed for headless GPU rendering. If GUI RDP is ever re-enabled on
Ubuntu 26.04:

- The UI moved from `Sharing` to **Settings > System > Remote Desktop >
  Remote Login** (not Desktop Sharing).
- If TPM init fails (`tcti:IO failure, using GKeyFile as fallback`),
  Settings may fail to save credentials silently; set them directly with
  `sudo grdctl --system rdp set-credentials phage "<password>"` and
  `sudo systemctl restart gnome-remote-desktop`.
- In Remmina, leave the **Domain** field completely blank (do not enter
  `WORKGROUP`), or `gnome-remote-desktop` rejects login with
  `Could not find user in SAM database`.
- Log out of `phage` locally before testing `Remote Login`.

## Gotchas

- Never commit Tailscale auth keys, WireGuard profiles, router/RDP
  credentials, DDNS hostnames, public IPs, or host MAC addresses to Git or
  Gix.
- Keep the PC PSU plugged in and switched on.
- Test from a phone hotspot (outside Boston LAN) after a full reboot before
  leaving for Connecticut.
