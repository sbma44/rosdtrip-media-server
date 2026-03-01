# Roadtrip Media Server

A self-contained Plex media server built on a Raspberry Pi 4, designed to work
completely offline in a car using a travel router. Stream movies and TV to
iPads with no internet connection required.

## Overview

- **What it is:** A Raspberry Pi 4 running Plex inside Docker, serving media
  from a USB SSD over a travel-router Wi-Fi network.
- **What works offline:** Plex playback to iOS clients, SMB file access from
  a laptop on the same Wi-Fi. Everything except Plex's cloud features (trailers,
  Discover, etc.).
- **Assumptions:** Pi 4 (any RAM), a travel router (GL.iNet or similar, USB-C
  powered), and a USB SSD with your media. Three iPads as clients.

```
[USB SSD] ─── Pi 4 ─── [Travel Router] ─── (Wi-Fi) ─── iPads
                             │
                         (Ethernet)
```

---

## Parts list

| Item | Notes |
|---|---|
| Raspberry Pi 4 (2 GB+ RAM) | 4 GB recommended |
| Pi USB-C power supply | Official or 3 A+ quality |
| Travel router | GL.iNet MT3000 / MT6000 or similar; USB-C powered |
| USB SSD + cable | 500 GB+ recommended; USB-A or USB-C to Pi |
| Short Ethernet cable | Pi LAN port → travel router LAN port |
| MicroSD card | 32 GB+; holds OS only — media goes on SSD |

---

## Repo layout

```
roadtrip-media-server/
  README.md
  LICENSE
  .env.example              # copy to .env; fill in your values
  docker-compose.yml        # Plex (+ optional containerized Samba)
  scripts/
    bootstrap.sh            # one-shot setup script
    mount_ssd.sh            # format/mount USB SSD helper
    healthcheck.sh          # verify all services are up
    backup_sd_notes.md      # how to rebuild after SD reflash
  system/
    fstab.example           # add SSD auto-mount entry to /etc/fstab
    sysctl.conf.example     # optional kernel tuning for LAN throughput
  samba/
    smb.conf                # install to /etc/samba/smb.conf (Option A)
  plex/
    allowed_lan_subnets.md  # Plex LAN Networks setting + format guide
    preferences_notes.md    # all Plex settings needed for offline use
```

---

## Storage layout on the SSD

```
/mnt/roadtrip/
  media/
    Movies/
    TV/
    Kids/
  appdata/
    plex/       ← Plex database/metadata — survives SD reflash
  staging/      ← drop files here first, then move to media/
```

The SSD holds both media and the Plex database. You can reflash the SD card
without losing library state. See `scripts/backup_sd_notes.md`.

---

## One-time setup at home

### 1. Flash the OS

Use **Raspberry Pi Imager** (https://www.raspberrypi.com/software/):
- OS: Raspberry Pi OS Lite (64-bit)
- Under Advanced Options: set hostname (e.g. `roadtrip-plex`), enable SSH,
  set username/password or paste an SSH public key.
- Write to SD card.

### 2. Boot and SSH

Insert SD card, connect Pi to your home network via Ethernet, and power on.

```bash
ssh pi@roadtrip-plex.local
# or ssh pi@<ip-from-router-dhcp>
```

### 3. Clone this repo

```bash
git clone https://github.com/<you>/roadtrip-media-server.git
cd roadtrip-media-server
chmod +x scripts/*.sh
```

### 4. Run bootstrap

```bash
# Option A (recommended): host-based Samba
./scripts/bootstrap.sh --with-samba

# Option B: containerized Samba (manage via docker compose)
./scripts/bootstrap.sh
```

Bootstrap installs Docker, optionally installs Samba, adds your user to the
`docker` group, creates `/mnt/roadtrip`, and prints next steps.

> After bootstrap, log out and back in (or run `newgrp docker`) so the docker
> group takes effect.

### 5. Mount the SSD and create folders

Plug in the USB SSD. Find its device name:

```bash
lsblk
```

Mount it (optionally format with `--format` if it's a fresh drive — **erases all data**):

```bash
./scripts/mount_ssd.sh /dev/sda
# or: ./scripts/mount_ssd.sh /dev/sda --format
```

The script prints the `fstab` line — add it to `/etc/fstab` so the SSD
auto-mounts on boot. See `system/fstab.example` for reference.

Create the directory structure and set ownership:

```bash
sudo mkdir -p /mnt/roadtrip/media/{Movies,TV,Kids}
sudo mkdir -p /mnt/roadtrip/appdata/plex
sudo mkdir -p /mnt/roadtrip/staging

# Replace 1000:1000 with the output of `id -u`:`id -g` if different
sudo chown -R 1000:1000 /mnt/roadtrip
```

### 6. Configure SMB

**Option A — Host-based Samba (recommended)**

```bash
sudo cp samba/smb.conf /etc/samba/smb.conf
sudo adduser media                   # create Linux user (set a strong password)
sudo smbpasswd -a media              # set the Samba password
sudo systemctl enable --now smbd
```

Verify:

```bash
smbclient -L localhost -U media
```

**Option B — Containerized Samba**

Edit `.env` to set `SAMBA_USER` and `SAMBA_PASS`, then start with the samba
profile:

```bash
docker compose --profile samba up -d
```

> If using Option B, ensure `PUID`/`PGID` in `.env` match the owner of
> `/mnt/roadtrip/media` so Plex and Samba share the same file ownership.

### 7. Configure environment and start Plex

```bash
cp .env.example .env
nano .env          # set TZ, PUID, PGID; optionally set PLEX_CLAIM
```

To get a claim token (needed only once, for initial server registration):
1. Visit https://www.plex.tv/claim while logged in.
2. Copy the token (valid for 4 minutes) into `.env` as `PLEX_CLAIM`.

Start Plex:

```bash
docker compose up -d
docker logs -f plex   # watch startup; Ctrl-C to stop following
```

### 8. Initial Plex configuration

Open Plex Web in your browser (from your laptop on the same network):

```
http://roadtrip-plex.local:32400/web
# or: http://<pi-ip>:32400/web
```

1. Sign in and name the server (e.g. "Roadtrip").
2. Add libraries:
   - **Movies** → `/data/Movies`
   - **TV Shows** → `/data/TV`
   - **Kids** → `/data/Kids` (type: Movies or TV)
3. Let Plex scan the library (may take a few minutes).
4. Configure offline settings (see **Plex offline settings** below).

After the server is claimed, remove or comment out `PLEX_CLAIM` in `.env` and
restart: `docker compose up -d`.

### 9. Configure the travel router

> This example uses the subnet `192.168.8.0/24`. Adjust if your router uses a
> different range.

1. Connect to the router admin UI (typically http://192.168.8.1).
2. Set the router to **Router mode** (not AP/bridge).
3. Set LAN subnet to `192.168.8.0/24` (or leave at default if already `192.168.8.x`).
4. Set a DHCP reservation: bind the Pi's MAC address → `192.168.8.10`.
5. Set DHCP range to `192.168.8.100`–`192.168.8.199`.
6. Disable **client isolation** / enable **client-to-client communication**.
7. Set a strong WPA2/WPA3 Wi-Fi password.
8. Leave the WAN port unconfigured (no cable in car).

Physical wiring:

```
Pi Ethernet port ──(short cable)── LAN port on travel router
iPads/laptops ──── router Wi-Fi
WAN port ────────── nothing (in car)
```

### 10. Test offline operation

**This is the most important step. Do it before any trip.**

1. Unplug the WAN cable from the router.
2. On each of the three iPads:
   - Open the Plex app → confirm the server appears.
   - Play a video → confirm **Direct Play** (not Transcoding).
3. Play simultaneously on all three iPads for at least 5 minutes.
4. Confirm SMB share is accessible from a laptop: `smb://192.168.8.10/Media`.

---

## Plex offline settings

These settings are required for reliable car operation. Apply them in the Plex
Web UI before unplugging from internet.

| Setting | Location | Value |
|---|---|---|
| LAN Networks | Settings → Remote Access | `192.168.8.0/24` |
| Allowed Networks | Settings → Remote Access | `192.168.8.0/24` |
| Allow insecure connections | Plex iOS app → Settings → Advanced | Always |

See `plex/allowed_lan_subnets.md` for the full guide and format recommendations,
and `plex/preferences_notes.md` for all server-side settings.

**Per-iPad prerequisite:** Each iPad must open the Plex app and access the
server at least once while online at home so the offline auth token is cached.

---

## Operating procedures

### Loading media

Connect a laptop to the travel router Wi-Fi (or home network when at home):

| Platform | SMB path |
|---|---|
| macOS / iOS Files | `smb://192.168.8.10/Media` |
| Windows | `\\192.168.8.10\Media` |
| Linux | `smb://192.168.8.10/Media` |

Credentials: the `media` user and password you set with `smbpasswd`.

Use the **Staging** share to drop large transfers, then move to the appropriate
`Movies/`, `TV/`, or `Kids/` subfolder when done. Plex will scan and add them
automatically.

### Starting and stopping services

```bash
# Start all services
docker compose up -d

# Stop all services
docker compose down

# Restart Plex only
docker compose restart plex

# Host Samba (Option A)
sudo systemctl start smbd
sudo systemctl stop smbd
sudo systemctl status smbd
```

### Checking health

```bash
./scripts/healthcheck.sh
```

Confirms: SSD mounted, Plex container running, Plex HTTP reachable, SMB up,
and prints the LAN IP and access URLs.

For detailed Plex logs:

```bash
docker logs plex              # last output
docker logs -f plex           # follow
docker logs --tail 50 plex    # last 50 lines
```

### Updating containers

```bash
docker compose pull           # pull latest images
docker compose up -d          # recreate containers with new images
docker image prune -f         # remove old image layers (optional)
```

---

## Router: Home vs Car

| Mode | WAN cable | Internet | Plex | SMB |
|---|---|---|---|---|
| **Home** | Plugged into home router | Yes | Yes | Yes |
| **Car** | Unplugged | No | Yes (LAN only) | Yes (LAN only) |

At home you can connect the travel router's WAN port to your home router for
internet access (updates, Plex metadata refresh). In the car, leave it
unplugged. Everything works on LAN only.

---

## Security notes

This system runs on a private, password-protected car LAN. The security model
is appropriate for that threat model:

- Wi-Fi: WPA2/WPA3 with a non-trivial password (at least 12 random characters).
- SMB: credential-required; no guest write access.
- SSH: use key-based auth or a strong password. Optionally restrict SSH to LAN:
  ```bash
  # /etc/ssh/sshd_config — add:
  ListenAddress 192.168.8.10
  ```
- Plex: runs as a non-root user (PUID/PGID). No ports exposed beyond 32400.

---

## Acceptance checklist

Run this before any trip to confirm the system meets all requirements.

- [ ] WAN unplugged, travel router running LAN only
- [ ] Pi reachable at `192.168.8.10` (ping or SSH)
- [ ] SMB share accessible from a laptop at `smb://192.168.8.10/Media`
- [ ] Plex Web reachable at `http://192.168.8.10:32400/web`
- [ ] iPad 1: plays a video for 5 minutes without buffering (Direct Play)
- [ ] iPad 2: plays a *different* video simultaneously for 5 minutes
- [ ] iPad 3: plays a *third different* video simultaneously for 5 minutes
- [ ] Power-cycle test:
  - Unplug Pi power
  - Wait 5 seconds, replug
  - Wait ~60 seconds for boot
  - Confirm Plex is accessible and all three iPads can play

If all boxes are checked, the system is road-ready.

---

## Troubleshooting

### iPad can't see Plex server

1. Confirm Pi and iPads are on the same subnet (`192.168.8.x`).
2. Check `network_mode: host` is set in `docker-compose.yml` — without it,
   GDM discovery won't work.
3. On the router, confirm client isolation is **disabled**.
4. Add the server manually in Plex iOS app:
   ☰ → Settings → Advanced → Manually Specify a Server → `http://192.168.8.10:32400`
5. Run `./scripts/healthcheck.sh` and check for errors.

### Playback triggers transcoding / buffering

- Check `plex/allowed_lan_subnets.md` for format recommendations.
- Re-encode problematic files with HandBrake (H.264 + AAC, SRT subtitles).
- Avoid PGS/VOBSUB image subtitles — they force burn-in transcode.
- In Plex iOS app: Settings → Video Quality → set Home Streaming to "Maximum".

### SMB auth fails / can't connect

```bash
# Verify the media user exists
id media

# Reset the Samba password
sudo smbpasswd -a media

# Check Samba status
sudo systemctl status smbd

# Test locally
smbclient //localhost/Media -U media
```

Also verify permissions:

```bash
ls -la /mnt/roadtrip/media/
# Owner should match PUID (default 1000)
sudo chown -R 1000:1000 /mnt/roadtrip/media
```

### SSD not mounting on boot

Check `/etc/fstab` contains the correct UUID and the `nofail` option.
Find the current UUID:

```bash
sudo blkid /dev/sda
```

Compare with the fstab entry and correct if needed. See `system/fstab.example`.

### Plex lost the library after reflash

The library is stored on the SSD at `/mnt/roadtrip/appdata/plex`. If it's empty,
the SSD may not be mounted. Run:

```bash
./scripts/healthcheck.sh
mountpoint /mnt/roadtrip
```

If not mounted, mount it and restart Plex: `docker compose restart plex`.

---

## License

MIT — see [LICENSE](LICENSE).
