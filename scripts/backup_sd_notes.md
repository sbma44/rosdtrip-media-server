# SD Card Backup Notes

The design of this system deliberately keeps all stateful data on the USB SSD,
so the SD card can be reflashed without losing your Plex library or media.

## What lives on the SD card (replaceable)

| Item | Backed up by |
|---|---|
| Raspberry Pi OS | Re-flash with Pi Imager |
| `/etc/fstab` | `system/fstab.example` in this repo |
| `/etc/samba/smb.conf` | `samba/smb.conf` in this repo |
| Docker images | Re-pulled on first `docker compose up` |
| This repo | Re-clone from GitHub |
| `.env` | Recreate from `.env.example` |

## What lives on the SSD (preserved across reflash)

| Item | Path |
|---|---|
| Movies, TV, Kids media | `/mnt/roadtrip/media/` |
| Plex metadata & database | `/mnt/roadtrip/appdata/plex/` |
| Staging area | `/mnt/roadtrip/staging/` |

Because Plex stores its full library database under `/mnt/roadtrip/appdata/plex`,
re-attaching the SSD after a reflash restores your entire library without
re-scanning.

## Reflash procedure

1. Flash a fresh Raspberry Pi OS Lite (64-bit) to the SD card.
2. Boot and SSH in (`ssh pi@<ip>` or via Pi Imager pre-config).
3. Clone this repo:
   ```bash
   git clone https://github.com/<you>/roadtrip-media-server.git
   cd roadtrip-media-server
   ```
4. Run bootstrap:
   ```bash
   ./scripts/bootstrap.sh --with-samba   # if using host Samba
   ```
5. Mount the SSD (it retains its UUID):
   ```bash
   sudo mount UUID=<your-uuid> /mnt/roadtrip
   ```
   Then restore the fstab line from `system/fstab.example`.
6. Recreate `.env`:
   ```bash
   cp .env.example .env && nano .env
   ```
7. Re-add the Samba user (if host Samba):
   ```bash
   sudo adduser media
   sudo smbpasswd -a media
   sudo systemctl start smbd
   ```
8. Start Plex:
   ```bash
   docker compose up -d
   ```
   Plex will find its existing database on the SSD and resume normally.

## Optional: image backup of the SD card

If you want a full SD image backup (e.g. before experimenting):

```bash
# On macOS/Linux — replace /dev/rdisk2 with your SD card device
sudo dd if=/dev/rdisk2 bs=4m | gzip > roadtrip-pi-$(date +%Y%m%d).img.gz
```

Use [PiShrink](https://github.com/Drewsif/PiShrink) to compress the image
before storing it.

## Tip: keep the repo up to date

Any time you change `smb.conf`, `docker-compose.yml`, or scripts, commit and
push so the repo is always the authoritative rebuild source.
