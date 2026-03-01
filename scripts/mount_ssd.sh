#!/usr/bin/env bash
# scripts/mount_ssd.sh
# Optional helper to format and/or mount the USB SSD.
# The device argument is REQUIRED — the script refuses to guess.
#
# Usage:
#   ./scripts/mount_ssd.sh /dev/sda            # mount only (assumes already ext4)
#   ./scripts/mount_ssd.sh /dev/sda --format   # format ext4 THEN mount (DESTRUCTIVE)
#
# After mounting, the script prints the fstab line needed for auto-mount on boot.
#
# WARNING: --format will ERASE ALL DATA on the target device.

set -euo pipefail

MOUNT_POINT="/mnt/roadtrip"

# ── Helpers ───────────────────────────────────────────────────────────────────
info() { echo "[mount_ssd] $*"; }
die()  { echo "[mount_ssd] ERROR: $*" >&2; exit 1; }

usage() {
  echo "Usage: $0 <device> [--format]"
  echo ""
  echo "  <device>   Block device for the USB SSD, e.g. /dev/sda"
  echo "             List available devices with: lsblk"
  echo "  --format   Optionally format the device as ext4 (DESTRUCTIVE)"
  exit 1
}

# ── Args ──────────────────────────────────────────────────────────────────────
if [[ $# -lt 1 ]]; then
  usage
fi

DEVICE="$1"
DO_FORMAT=false

for arg in "${@:2}"; do
  case "$arg" in
    --format) DO_FORMAT=true ;;
    *) die "Unknown argument: $arg" ;;
  esac
done

# ── Validate device ───────────────────────────────────────────────────────────
if [[ ! -b "${DEVICE}" ]]; then
  die "'${DEVICE}' is not a block device. Check with: lsblk"
fi

# Safety: refuse to operate on the system disk (mmcblk0 is the SD card on Pi)
if echo "${DEVICE}" | grep -qE '^/dev/mmcblk'; then
  die "Refusing to operate on '${DEVICE}' — looks like the SD card."
fi

# ── Confirm if formatting ─────────────────────────────────────────────────────
if [[ "${DO_FORMAT}" == "true" ]]; then
  echo ""
  echo "  !! WARNING !!"
  echo "  You are about to format ${DEVICE} as ext4."
  echo "  ALL DATA on this device will be PERMANENTLY ERASED."
  echo ""
  read -r -p "  Type YES (uppercase) to confirm: " CONFIRM
  if [[ "${CONFIRM}" != "YES" ]]; then
    die "Aborted by user."
  fi

  info "Unmounting any existing partitions on ${DEVICE}..."
  # Best-effort unmount; ignore errors if not mounted
  sudo umount "${DEVICE}"* 2>/dev/null || true

  info "Formatting ${DEVICE} as ext4..."
  sudo mkfs.ext4 -L roadtrip "${DEVICE}"
fi

# ── Mount ─────────────────────────────────────────────────────────────────────
info "Creating mount point ${MOUNT_POINT}..."
sudo mkdir -p "${MOUNT_POINT}"

if mountpoint -q "${MOUNT_POINT}"; then
  info "${MOUNT_POINT} is already mounted."
else
  info "Mounting ${DEVICE} at ${MOUNT_POINT}..."
  sudo mount "${DEVICE}" "${MOUNT_POINT}"
fi

# ── Retrieve UUID ─────────────────────────────────────────────────────────────
UUID=$(sudo blkid -s UUID -o value "${DEVICE}")
if [[ -z "${UUID}" ]]; then
  die "Could not determine UUID for ${DEVICE}."
fi

info "Mounted successfully. UUID=${UUID}"

# ── Print fstab line ──────────────────────────────────────────────────────────
echo ""
echo "=========================================================="
echo " Add this line to /etc/fstab for auto-mount on boot:"
echo "=========================================================="
echo ""
echo "UUID=${UUID}  ${MOUNT_POINT}  ext4  defaults,noatime,nofail  0  2"
echo ""
echo "Then run: sudo systemctl daemon-reload"
echo "      or: sudo mount -a   (to verify without rebooting)"
echo ""
echo "See system/fstab.example in the repo for a full example."
echo "=========================================================="
