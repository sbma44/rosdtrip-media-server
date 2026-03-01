# Plex: LAN Networks / Allowed Subnets

## Car network design

| Component | Value |
|---|---|
| Travel router LAN subnet | `192.168.8.0/24` |
| Pi static / reserved IP | `192.168.8.10` |
| DHCP range (clients) | `192.168.8.100 – 192.168.8.199` |

## String to enter in Plex settings

Navigate to: **Settings → Remote Access → (scroll down) → LAN Networks**

Enter exactly:

```
192.168.8.0/24
```

Some Plex versions also show a field called **Allowed Networks** — set that to the same value.

> **Why this matters:** Without this setting, Plex may attempt remote (cloud-relayed)
> playback even for local clients, or refuse to stream at all when WAN is absent.

## Step-by-step (Plex Web UI)

1. Open Plex Web on the Pi while still connected to the internet at home:
   `http://192.168.8.10:32400/web`
2. Click your avatar → **Settings**.
3. Under **Settings → Remote Access**, scroll to the bottom.
4. Find **LAN Networks** (and/or **Allowed Networks**).
5. Enter `192.168.8.0/24` and click **Save Changes**.
6. Restart the Plex container to apply:
   ```bash
   docker compose restart plex
   ```

## Subtitle and format notes

To avoid transcoding (which can cause buffering or fail without WAN):

| Concern | Recommendation |
|---|---|
| **Video codec** | H.264 (AVC) is natively supported by all iPads; H.265/HEVC works on iPad Air 4+ |
| **Audio codec** | AAC or AC3/DTS passthrough; avoid TrueHD which may force transcode |
| **Subtitles** | Use SRT/ASS external subtitles, or embedded text-based tracks. Avoid image-based (PGS/VOBSUB) subtitles — they trigger video burn-in transcode |
| **Container** | MKV and MP4 both work; MP4 tends to be safer for Direct Play on iOS |
| **Resolution** | 1080p is the sweet spot; 4K may require transcoding on older iPads |

### Checking Direct Play in the Plex iOS app

During playback, tap the screen → tap the quality indicator (top right) →
it should show **Direct Play**. If it shows **Transcoding**, check the format
notes above and re-encode problem files with HandBrake.

## Recommended HandBrake preset for iPad compatibility

- Preset: **Apple → Apple 1080p60 SuperHQ** (or H.264 MKF 1080p30)
- Subtitles: select "Foreign Audio Scan" and add SRT tracks; do **not** burn in
- Audio: AAC stereo + optional AC3 5.1 passthrough
