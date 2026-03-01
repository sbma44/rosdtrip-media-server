# Plex Server Preferences Notes

These notes document the settings required for reliable offline (in-car) operation.
They supplement `plex/allowed_lan_subnets.md`.

## Critical settings for offline use

### 1. LAN Networks

**Setting:** Settings → Remote Access → LAN Networks
**Value:** `192.168.8.0/24`

Tells Plex which subnet is "local". Clients on this subnet get direct LAN
streaming instead of cloud relay. Without this, Plex may fail to stream when
there is no internet.

### 2. Enable local network discovery

Plex uses GDM (G'Day Mate) multicast to help iOS clients auto-discover the
server. Because we use `network_mode: host` in Docker, the Pi's IP is directly
exposed and GDM works without extra configuration.

If clients still can't auto-discover the server, add it manually in the Plex app:
- iOS Plex app → (☰) → Settings → Advanced → Manually Specify a Server
- Enter `http://192.168.8.10:32400`

### 3. Disable relay / prefer direct connections

**Setting:** Settings → Remote Access
- Uncheck "Enable Relay" if visible (depends on Plex version)
- Ensure "Allow clients on local networks to access my server without
  authentication" is ON (or test with credentials — either works offline)

### 4. Online media sources (cosmetic)

When offline, Plex's online features (trailers, Discover, etc.) will not load.
This is harmless but can cause long loading times in the UI. You can disable
these in:
**Settings → Online Media Sources** → disable what you don't need.

## Per-client iPad setup (do this at home with internet)

Each iPad must authenticate to Plex and access the server at least once while
online, so the offline token is cached.

1. Install the **Plex** app from the App Store.
2. Sign in to a Plex account (managed user or full account).
3. Open the app — it should auto-discover the server on the home network.
4. Play any file for at least 30 seconds to confirm Direct Play works.
5. In Plex app settings on the iPad:
   - **Quality** → set "Remote streaming" to Auto or a high bitrate; set
     "Home streaming" to Original or Maximum.
   - **Advanced** → Enable "Allow Insecure Connections" = Always (the car LAN
     has no HTTPS cert).

## Plex token / claim

The `PLEX_CLAIM` environment variable in `docker-compose.yml` is only needed
once, during the very first server setup, to link the server to your Plex account.

After the server is claimed:
1. Comment out or remove the `PLEX_CLAIM` line from `.env`.
2. Restart the container: `docker compose up -d`.

If you reflash the SD card but the SSD (with Plex data) is intact, the server
is already claimed — `PLEX_CLAIM` is not needed again.

## Transcoding considerations

The Pi 4's CPU can transcode roughly 1–2 simultaneous 1080p streams in software.
For three simultaneous viewers, **all content should Direct Play**. See
`plex/allowed_lan_subnets.md` for format recommendations.

Hardware transcoding on the Pi 4 requires a Plex Pass subscription and
additional configuration; it is not needed if content is properly encoded.

## Preferences.xml location

Plex stores all its preferences in:
```
/mnt/roadtrip/appdata/plex/Library/Application Support/Plex Media Server/Preferences.xml
```

This file is on the SSD and survives SD card reflash. You can inspect it to
verify settings were applied, but editing it directly is not recommended — use
the Web UI instead.
