#!/usr/bin/env bash
set -euo pipefail

# Ganti ke "VANILLA" wok kalo gamau GAPPS
IMAGE_TYPE="GAPPS"

if [ "${XDG_SESSION_TYPE:-}" != "wayland" ]; then
    echo "PERINGATAN: sesi Wayland tidak terdeteksi. Waydroid butuh Wayland."
fi

echo "==> Memasang Waydroid..."
sudo pacman -Syu --needed waydroid

echo "==> Inisialisasi Waydroid ($IMAGE_TYPE)..."
if [ "$IMAGE_TYPE" = "GAPPS" ]; then
    sudo waydroid init -s GAPPS
else
    sudo waydroid init
fi

echo "==> Activate port forwarding"
echo "net.ipv4.ip_forward = 1" | sudo tee /etc/sysctl.d/99-waydroid.conf >/dev/null
sudo sysctl -p /etc/sysctl.d/99-waydroid.conf

echo "==> Mengatur firewall"
if command -v ufw >/dev/null 2>&1 && sudo env LC_ALL=C ufw status | grep -q "Status: active"; then
    sudo ufw allow in on waydroid0 to any port 67 proto udp
    sudo ufw allow in on waydroid0 to any port 53
    sudo ufw route allow in on waydroid0
    sudo ufw route allow out on waydroid0
elif command -v firewall-cmd >/dev/null 2>&1 && sudo systemctl is-active --quiet firewalld; then
    sudo firewall-cmd --zone=trusted --add-interface=waydroid0 --permanent
    sudo firewall-cmd --reload
fi

echo "==> Menjalankan layanan waydroid-container..."
sudo systemctl enable --now waydroid-container

echo "==> Selesai! kalau gak keluar jalanin ajah:waydroid show-full-ui"
