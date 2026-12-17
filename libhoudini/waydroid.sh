#!/usr/bin/env bash
set -euo pipefail

# Ganti ke "VANILLA" wok kalo gamau GAPPS
IMAGE_TYPE="GAPPS"
SCRIPT_DIR="$HOME/waydroid_script"

if [ "$EUID" -eq 0 ]; then
    echo "Jalankan sebagai user biasa, tanpa sudo." >&2
    exit 1
fi

# Penerjemah ARM: Intel pakai libhoudini, AMD pakai libndk
if [ "$(uname -m)" != "x86_64" ]; then
    ARM_LAYER=""
elif grep -q "GenuineIntel" /proc/cpuinfo; then
    ARM_LAYER="libhoudini"
else
    ARM_LAYER="libndk"
fi

if [ "${XDG_SESSION_TYPE:-}" != "wayland" ]; then
    echo "PERINGATAN: sesi Wayland tidak terdeteksi. Waydroid butuh Wayland."
fi

echo "==> Memasang Waydroid..."
sudo pacman -Syu --needed waydroid git python lzip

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

if [ -n "$ARM_LAYER" ]; then
    echo "==> Memasang $ARM_LAYER..."
    if [ ! -d "$SCRIPT_DIR" ]; then
        git clone https://github.com/casualsnek/waydroid_script "$SCRIPT_DIR"
    fi
    python3 -m venv "$SCRIPT_DIR/venv"
    "$SCRIPT_DIR/venv/bin/pip" install -r "$SCRIPT_DIR/requirements.txt"
    (cd "$SCRIPT_DIR" && sudo venv/bin/python3 main.py install "$ARM_LAYER")
fi

echo "==> Menjalankan layanan waydroid-container..."
sudo systemctl enable waydroid-container
sudo systemctl restart waydroid-container

echo "==> Selesai! kalau gak keluar jalanin ajah: waydroid show-full-ui"
