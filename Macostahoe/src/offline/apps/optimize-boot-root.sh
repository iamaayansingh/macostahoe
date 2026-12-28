#!/usr/bin/env bash
# Idempotent root-level RAM & CPU boot optimizer for Kali + KDE Plasma Wayland.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

DISABLE_SERVICES=0
for arg in "$@"; do
    case "$arg" in
        --disable-services) DISABLE_SERVICES=1 ;;
    esac
done

echo "[1/5] Enabling zram compressed RAM swap (lz4)..."
if systemctl list-unit-files zramswap.service >/dev/null 2>&1; then
    systemctl enable --now zramswap.service || true
fi

if [[ "${DISABLE_SERVICES}" -eq 1 ]]; then
    echo "[2/5] Disabling optional background timers & services (--disable-services)..."
    SYSTEM_UNITS=(
        chkrootkit.timer
        lynis.timer
        geoipupdate.timer
        plocate-updatedb.timer
        man-db.timer
        exim4-base.timer
        lighttpd-maint.timer
        sysstat-collect.timer
        sysstat-rotate.timer
        sysstat-summary.timer
        apt-daily.timer
        apt-daily-upgrade.timer
    )
    for unit in "${SYSTEM_UNITS[@]}"; do
        systemctl disable --now "$unit" 2>/dev/null || true
    done
else
    echo "[2/5] Keeping system services intact (pass --disable-services to disable noisy timers)..."
fi

echo "[3/5] Capping systemd-journald memory & disk usage..."
mkdir -p /etc/systemd/journald.conf.d
cat <<'EOF' > /etc/systemd/journald.conf.d/99-lowram.conf
[Journal]
SystemMaxUse=20M
RuntimeMaxUse=16M
EOF
journalctl --vacuum-size=20M >/dev/null 2>&1 || true

echo "[4/5] Applying low-RAM vm sysctl tuning..."
cat <<'EOF' > /etc/sysctl.d/99-lowram.conf
vm.swappiness = 60
vm.vfs_cache_pressure = 100
vm.dirty_background_ratio = 5
vm.dirty_ratio = 10
EOF
sysctl --system >/dev/null 2>&1 || true

echo "[5/5] Allowing AirDrop / LocalSend (port 53317 + multicast) in UFW firewall..."
if command -v ufw >/dev/null 2>&1; then
    ufw allow 53317/tcp comment 'MacTahoe AirDrop / LocalSend TCP' || true
    ufw allow 53317/udp comment 'MacTahoe AirDrop / LocalSend UDP' || true
    ufw allow in proto udp to 224.0.0.167 port 53317 comment 'MacTahoe AirDrop / LocalSend multicast' || true
fi

echo "Done. Reboot or run 'ram-cleaner --status' to verify."
