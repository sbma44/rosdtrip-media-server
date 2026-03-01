#!/usr/bin/env bash
# scripts/healthcheck.sh
# Quick status check for the Roadtrip Media Server.
# Prints a summary and exits 0 if everything is up, 1 if anything is wrong.

set -uo pipefail

MOUNT_POINT="/mnt/roadtrip"
PLEX_PORT=32400

PASS=0
FAIL=1
overall=0

# ── Helpers ───────────────────────────────────────────────────────────────────
ok()   { echo "  [OK]   $*"; }
fail() { echo "  [FAIL] $*"; overall=1; }
info() { echo "  [INFO] $*"; }

check_header() { echo ""; echo "==> $*"; }

# ── 1. SSD mounted ────────────────────────────────────────────────────────────
check_header "SSD mount point (${MOUNT_POINT})"
if mountpoint -q "${MOUNT_POINT}"; then
  ok "${MOUNT_POINT} is mounted."
  DEVICE=$(findmnt -n -o SOURCE "${MOUNT_POINT}")
  info "Device: ${DEVICE}"
else
  fail "${MOUNT_POINT} is NOT mounted."
  info "Run: ./scripts/mount_ssd.sh /dev/sda"
fi

# ── 2. Plex container ─────────────────────────────────────────────────────────
check_header "Plex container"
if command -v docker &>/dev/null; then
  PLEX_STATE=$(docker inspect --format '{{.State.Status}}' plex 2>/dev/null || echo "not_found")
  if [[ "${PLEX_STATE}" == "running" ]]; then
    ok "Plex container is running."
  else
    fail "Plex container is not running (state: ${PLEX_STATE})."
    info "Start with: docker compose up -d"
  fi
else
  fail "Docker is not installed or not in PATH."
fi

# ── 3. Plex HTTP reachable ────────────────────────────────────────────────────
check_header "Plex HTTP endpoint (localhost:${PLEX_PORT}/identity)"
if command -v curl &>/dev/null; then
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
    --max-time 5 "http://localhost:${PLEX_PORT}/identity" 2>/dev/null || echo "000")
  if [[ "${HTTP_CODE}" == "200" ]]; then
    ok "Plex responded HTTP 200."
  else
    fail "Plex did not respond (HTTP ${HTTP_CODE})."
  fi
else
  info "curl not found; skipping HTTP check."
fi

# ── 4. SMB (host Samba) ───────────────────────────────────────────────────────
check_header "Samba service (host smbd)"
if systemctl is-enabled smbd &>/dev/null 2>&1; then
  if systemctl is-active --quiet smbd; then
    ok "smbd is running."
  else
    fail "smbd is enabled but NOT running."
    info "Start with: sudo systemctl start smbd"
  fi
else
  info "smbd is not enabled on this host (using containerized Samba or skipped)."
fi

# ── 5. LAN IP and URLs ────────────────────────────────────────────────────────
check_header "Network"
# Find the Ethernet IP (eth0 or en*), fall back to any non-loopback IPv4
LAN_IP=$(ip -4 addr show eth0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)
if [[ -z "${LAN_IP}" ]]; then
  LAN_IP=$(ip -4 addr show 2>/dev/null \
    | grep -oP '(?<=inet\s)\d+(\.\d+){3}' \
    | grep -v '^127\.' | head -1)
fi

if [[ -n "${LAN_IP}" ]]; then
  ok "LAN IP: ${LAN_IP}"
  info "Plex Web:  http://${LAN_IP}:${PLEX_PORT}/web"
  info "SMB share: smb://${LAN_IP}/Media"
  info "mDNS:      http://$(hostname).local:${PLEX_PORT}/web"
else
  fail "Could not determine LAN IP."
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
if [[ "${overall}" -eq 0 ]]; then
  echo "All checks passed."
else
  echo "One or more checks FAILED. Review output above."
fi

exit "${overall}"
