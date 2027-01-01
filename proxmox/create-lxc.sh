#!/usr/bin/env bash
set -euo pipefail

# ================= НАСТРОЙКИ ХОСТА =================
CT_ID=100
CT_HOSTNAME="docker-cloud-srv"
CT_IP="192.168.0.22/24"
CT_GW="192.168.0.1"
CT_STORAGE="local-lvm"
CT_TEMPLATE="local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst"
CT_DISK="60"          # ГБ (с запасом под Nextcloud и образы)
CT_RAM="4096"         # МБ (Nextcloud + OnlyOffice требуют памяти)
CT_CORES="2"
SSH_KEY_PATH="$HOME/.ssh/id_rsa.pub"
# ===================================================

echo "[1/3] Создание LXC $CT_ID ($CT_HOSTNAME)..."
pct create "$CT_ID" "$CT_TEMPLATE" \
  --hostname "$CT_HOSTNAME" \
  --storage "$CT_STORAGE" \
  --rootfs "${CT_STORAGE}:${CT_DISK}" \
  --memory "$CT_RAM" \
  --cores "$CT_CORES" \
  --net0 "name=eth0,bridge=vmbr0,ip=${CT_IP},gw=${CT_GW}" \
  --features "nesting=1,keyctl=1" \
  --unprivileged 1 \
  --onboot 1 \
  --ssh-public-keys "$SSH_KEY_PATH"

echo "[2/3] Проброс /dev/net/tun для работы NetBird (/etc/pve/lxc/${CT_ID}.conf)..."
cat <<EOF >> "/etc/pve/lxc/${CT_ID}.conf"
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
EOF

echo "[3/3] Запуск контейнера..."
pct start "$CT_ID"
echo "✅ LXC $CT_ID запущен. Переходите к настройке внутри контейнера."
