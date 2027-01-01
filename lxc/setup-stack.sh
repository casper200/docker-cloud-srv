#!/usr/bin/env bash
set -euo pipefail

# ================= ПЕРЕМЕННЫЕ ОКРУЖЕНИЯ =================
STACK_DIR="/opt/nextcloud-stack"
NETBIRD_SETUP_KEY="${NETBIRD_SETUP_KEY:-}"
DOMAIN_CLOUD="cloud.examlpe.com"
DOMAIN_OFFICE="office.example.com"
EMAIL="E-mail"
# ========================================================

echo "[1/6] Базовые пакеты и настройка локали ru_RU.UTF-8..."
apt-get update
apt-get install -y curl git sudo ca-certificates gnupg locales
sed -i '/ru_RU.UTF-8/s/^# //g' /etc/locale.gen
locale-gen ru_RU.UTF-8
update-locale LANG=ru_RU.UTF-8

echo "[2/6] Установка Docker..."
if ! command -v docker &> /dev/null; then
  curl -fsSL https://docker.com -o get-docker.sh
  sh get-docker.sh
  rm -f get-docker.sh
fi

echo "[3/6] Установка и запуск NetBird..."
if ! command -v netbird &> /dev/null; then
  curl -fsSL https://netbird.io | sh
fi

if [ -n "$NETBIRD_SETUP_KEY" ]; then
  netbird up --setup-key "$NETBIRD_SETUP_KEY"
else
  echo "⚠️ NETBIRD_SETUP_KEY не передан. Выполните вручную: netbird up --setup-key <КЛЮЧ>"
fi

echo "[4/6] Подготовка директории $STACK_DIR и файлов конфигурации..."
mkdir -p "$STACK_DIR"
cd "$STACK_DIR"

# Создание Caddyfile (итоговое рабочее решение вместо GoDoxy)
cat <<EOF > Caddyfile
{
    email ${EMAIL}
}

${DOMAIN_CLOUD} {
    reverse_proxy nextcloud-app:80
}

${DOMAIN_OFFICE} {
    reverse_proxy onlyoffice-ds:80
}
EOF

# Создание docker-compose.yml
cat <<'EOF' > docker-compose.yml
services:
  caddy:
    image: caddy:latest
    container_name: caddy
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile
      - caddy_data:/data
      - caddy_config:/config

  db:
    image: mariadb:10.11
    container_name: nextcloud-db
    restart: unless-stopped
    command: --transaction-isolation=READ-COMMITTED --log-bin=binlog --binlog-format=ROW
    volumes:
      - db_data:/var/lib/mysql
    env_file:
      - .env

  nextcloud-app:
    image: nextcloud:latest
    container_name: nextcloud-app
    restart: unless-stopped
    depends_on:
      - db
    volumes:
      - nextcloud_data:/var/www/html
    env_file:
      - .env

  onlyoffice-ds:
    image: onlyoffice/documentserver:latest
    container_name: onlyoffice-ds
    restart: unless-stopped
    env_file:
      - .env

volumes:
  caddy_data:
  caddy_config:
  db_data:
  nextcloud_data:
EOF

echo "[5/6] Запуск контейнеров..."
if [ ! -f .env ]; then
  echo "⚠️ Файл .env не найден! Создайте его на основе .env.example перед запуском."
  exit 1
fi

docker compose up -d --remove-orphans

echo "[6/6] Ожидание инициализации Nextcloud и применение occ-настроек..."
sleep 25
docker compose exec -u www-data nextcloud-app php occ config:system:set trusted_domains 1 --value="${DOMAIN_CLOUD}"
docker compose exec -u www-data nextcloud-app php occ config:system:set trusted_domains 2 --value="nextcloud-app"
docker compose exec -u www-data nextcloud-app php occ config:system:set overwriteprotocol --value="https"
docker compose exec -u www-data nextcloud-app php occ config:system:set allow_local_remote_servers --value=true --type=boolean

echo "✅ Стек успешно развернут и настроен!"
