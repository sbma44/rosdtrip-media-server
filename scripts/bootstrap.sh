#!/usr/bin/env bash
# scripts/bootstrap.sh
# One-shot installer for the Roadtrip Media Server on Raspberry Pi OS Lite (64-bit).
# Run as a regular user with sudo access — do NOT run as root.
#
# Usage:
#   chmod +x scripts/bootstrap.sh
#   ./scripts/bootstrap.sh [--with-samba]
#
# Flags:
#   --with-samba   Also install host-based Samba (Option A). Skip if using
#                  containerized Samba (Option B) via docker-compose.

set -euo pipefail

# ── Helpers ───────────────────────────────────────────────────────────────────
info()  { echo "[bootstrap] $*"; }
warn()  { echo "[bootstrap] WARN: $*" >&2; }
die()   { echo "[bootstrap] ERROR: $*" >&2; exit 1; }

require_non_root() {
  if [[ "${EUID}" -eq 0 ]]; then
    die "Do not run this script as root. Run as a regular user with sudo access."
  fi
}

# ── Args ─────────────────────────────────────────────────────────────────────
WITH_SAMBA=false
for arg in "$@"; do
  case "$arg" in
    --with-samba) WITH_SAMBA=true ;;
    *) die "Unknown argument: $arg" ;;
  esac
done

# ── Pre-flight ────────────────────────────────────────────────────────────────
require_non_root
info "Starting bootstrap (with-samba=${WITH_SAMBA})"

# ── System update ─────────────────────────────────────────────────────────────
info "Updating apt package lists..."
sudo apt-get update -y

info "Upgrading installed packages..."
sudo apt-get upgrade -y

# ── Docker ────────────────────────────────────────────────────────────────────
if command -v docker &>/dev/null; then
  info "Docker already installed: $(docker --version)"
else
  info "Installing Docker via official convenience script..."
  curl -fsSL https://get.docker.com | sudo sh
fi

# Ensure docker compose plugin is available (included in Docker Engine >= 23)
if ! docker compose version &>/dev/null; then
  info "Installing docker-compose-plugin..."
  sudo apt-get install -y docker-compose-plugin
fi

# ── Add current user to docker group ─────────────────────────────────────────
if groups "${USER}" | grep -qw docker; then
  info "User '${USER}' is already in the docker group."
else
  info "Adding '${USER}' to the docker group..."
  sudo usermod -aG docker "${USER}"
  warn "Group change requires a new login to take effect."
  warn "After bootstrap completes, run: newgrp docker"
  warn "Or log out and back in before running docker commands."
fi

# ── Optional packages ─────────────────────────────────────────────────────────
info "Installing avahi-daemon (mDNS for .local hostname resolution)..."
sudo apt-get install -y avahi-daemon
sudo systemctl enable --now avahi-daemon

# ── Host-based Samba (Option A) ───────────────────────────────────────────────
if [[ "${WITH_SAMBA}" == "true" ]]; then
  info "Installing Samba..."
  sudo apt-get install -y samba

  info "Installing samba/smb.conf to /etc/samba/smb.conf..."
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  REPO_ROOT="$(dirname "${SCRIPT_DIR}")"
  if [[ -f "${REPO_ROOT}/samba/smb.conf" ]]; then
    sudo cp "${REPO_ROOT}/samba/smb.conf" /etc/samba/smb.conf
    sudo systemctl enable smbd
    info "smb.conf installed. Samba will start after you add the media user:"
    info "  sudo adduser media"
    info "  sudo smbpasswd -a media"
    info "  sudo systemctl start smbd"
  else
    warn "samba/smb.conf not found in repo root. Copy it manually."
  fi
fi

# ── Mount point ───────────────────────────────────────────────────────────────
info "Creating mount point /mnt/roadtrip..."
sudo mkdir -p /mnt/roadtrip

# ── Next steps ────────────────────────────────────────────────────────────────
echo ""
echo "========================================================"
echo " Bootstrap complete. Next steps:"
echo "========================================================"
echo ""
echo "1. Mount your USB SSD:"
echo "   Run: ./scripts/mount_ssd.sh /dev/sda"
echo "   (Replace /dev/sda with the correct device — check with: lsblk)"
echo ""
echo "2. Create the directory structure on the SSD:"
echo "   sudo mkdir -p /mnt/roadtrip/media/{Movies,TV,Kids}"
echo "   sudo mkdir -p /mnt/roadtrip/appdata/plex"
echo "   sudo mkdir -p /mnt/roadtrip/staging"
echo "   sudo chown -R \${USER}:\${USER} /mnt/roadtrip"
echo ""
echo "3. Copy and edit the environment file:"
echo "   cp .env.example .env && nano .env"
echo ""
if [[ "${WITH_SAMBA}" == "true" ]]; then
  echo "4. Add the Samba media user:"
  echo "   sudo adduser media"
  echo "   sudo smbpasswd -a media"
  echo "   sudo systemctl start smbd"
  echo ""
  echo "5. Start Plex:"
else
  echo "4. Start Plex:"
fi
echo "   docker compose up -d"
echo ""
echo "6. Verify everything is healthy:"
echo "   ./scripts/healthcheck.sh"
echo ""
if groups "${USER}" | grep -qw docker; then
  : # already in group
else
  echo "IMPORTANT: Log out and back in (or run 'newgrp docker') before"
  echo "running docker commands as '${USER}'."
  echo ""
fi
echo "========================================================"
