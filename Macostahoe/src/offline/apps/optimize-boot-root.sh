#!/usr/bin/env bash
# Idempotent root-level RAM & CPU boot optimizer for Kali + KDE Plasma Wayland.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

echo "[1/5] Enabling zram compressed RAM swap (lz4)..."
if systemctl list-unit-files zramswap.service >/dev/null 2>&1; then
    systemctl enable --now zramswap.service || true
fi

echo "[2/5] Disabling noisy background timers & non-essential system services (keeping Bluetooth enabled)..."
systemctl enable --now bluetooth.service 2>/dev/null || true
SYSTEM_UNITS=(
    bolt.service
    cron.service
    cups.service
    cups.path
    cups-browsed.service
    ModemManager.service
    accounts-daemon.service
    nvidia-persistenced.service
    haveged.service
    power-profiles-daemon.service
    ollama.service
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

echo "[3/5] Capping systemd-journald memory & disk usage..."
mkdir -p /etc/systemd/journald.conf.d
cat <<'EOF' > /etc/systemd/journald.conf.d/99-lowram.conf
[Journal]
SystemMaxUse=20M
RuntimeMaxUse=16M
EOF
systemctl restart systemd-journald || true
journalctl --vacuum-size=20M >/dev/null 2>&1 || true

echo "[4/5] Applying low-RAM vm sysctl tuning..."
cat <<'EOF' > /etc/sysctl.d/99-lowram.conf
vm.swappiness = 60
vm.vfs_cache_pressure = 100
vm.dirty_background_ratio = 5
vm.dirty_ratio = 10
EOF
sysctl --system >/dev/null 2>&1 || true

echo "[5/6] Allowing AirDrop / LocalSend (port 53317 + multicast) in UFW firewall..."
if command -v ufw >/dev/null 2>&1; then
    ufw allow 53317/tcp comment 'MacTahoe AirDrop / LocalSend TCP' || true
    ufw allow 53317/udp comment 'MacTahoe AirDrop / LocalSend UDP' || true
    ufw allow in proto udp to 224.0.0.167 port 53317 comment 'MacTahoe AirDrop / LocalSend multicast' || true
fi

echo "[6/6] Cleaning leaked SDDM Xorg & dropping kernel caches..."
pkill -9 -f sddm-greeter 2>/dev/null || true
if pgrep -x kwin_wayland >/dev/null 2>&1; then
    pkill -9 -f '/usr/lib/xorg/Xorg.*-auth /run/sddm/' 2>/dev/null || true
fi
sync
echo 3 > /proc/sys/vm/drop_caches
echo 1 > /proc/sys/vm/compact_memory 2>/dev/null || true

echo "Done. Reboot or run 'ram-cleaner --status' to verify."
