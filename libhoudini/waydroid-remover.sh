#!/usr/bin/env bash
# Menghapus Waydroid beserta aplikasi dan data game (CachyOS / Arch).
# Jalankan: sudo bash remove-waydroid.sh
set -euo pipefail
shopt -s nullglob

if [[ $EUID -ne 0 || -z "${SUDO_USER:-}" || "$SUDO_USER" == root ]]; then
    echo "Jalankan dari user biasa dengan: sudo bash $0" >&2
    exit 1
fi
USER_HOME=$(getent passwd "$SUDO_USER" | cut -d: -f6)
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || { echo "Folder home tidak ditemukan." >&2; exit 1; }

TARGETS=(
    /var/lib/waydroid
    /etc/waydroid-extra
    /usr/share/waydroid-extra
    "$USER_HOME/.local/share/waydroid"
    "$USER_HOME/waydroid_script"
    "$USER_HOME/Downloads/waydroid_script"
)
SHORTCUTS=("$USER_HOME"/.local/share/applications/[Ww]aydroid*.desktop)
mapfile -t PACKAGES < <(pacman -Qq | grep -E '^waydroid($|-)' || true)

echo "Yang akan DIHAPUS PERMANEN:"
for p in "${TARGETS[@]}" "${SHORTCUTS[@]}"; do
    [[ -e "$p" ]] && echo "  $p"
done
echo "Paket: ${PACKAGES[*]:-(tidak ada)}"
read -rp "Ketik HAPUS untuk lanjut: " answer
[[ "$answer" == "HAPUS" ]] || { echo "Dibatalkan."; exit 0; }

# Hentikan Waydroid
sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" \
    waydroid session stop 2>/dev/null || true
waydroid container stop 2>/dev/null || true
systemctl disable --now waydroid-container.service 2>/dev/null || true

# Lepas semua mount. Penting: folder host yang di-share ke Waydroid
# (bind mount) bisa ikut terhapus kalau masih terpasang.
mounted_under() {
    findmnt -rn -o TARGET | while IFS= read -r m; do
        m=$(printf '%b' "$m")
        for t in "${TARGETS[@]}"; do
            if [[ "$m" == "$t" || "$m" == "$t"/* ]]; then echo "$m"; fi
        done
    done | sort -r
}
while IFS= read -r m; do
    umount "$m" || true
done < <(mounted_under)

LEFT=$(mounted_under)
if [[ -n "$LEFT" ]]; then
    echo "Masih ada mount aktif, dibatalkan supaya aman:" >&2
    echo "$LEFT" >&2
    echo "Reboot, lalu jalankan script ini lagi." >&2
    exit 1
fi

if (( ${#PACKAGES[@]} )); then
    pacman -Rns "${PACKAGES[@]}"
fi

rm -rf --one-file-system -- "${TARGETS[@]}"
rm -f -- "${SHORTCUTS[@]}"

# Batalkan perubahan sysctl dan firewall dari installer
rm -f /etc/sysctl.d/99-waydroid.conf
if command -v ufw >/dev/null 2>&1; then
    ufw delete allow in on waydroid0 to any port 67 proto udp || true
    ufw delete allow in on waydroid0 to any port 53 || true
    ufw route delete allow in on waydroid0 || true
    ufw route delete allow out on waydroid0 || true
fi
if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    firewall-cmd --zone=trusted --remove-interface=waydroid0 --permanent || true
    firewall-cmd --reload || true
fi

echo "Selesai. Waydroid dan datanya sudah dihapus."
