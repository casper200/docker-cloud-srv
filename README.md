# Homelab Cloud Infrastructure (Proxmox LXC + NetBird + Caddy + Nextcloud & OnlyOffice)

Автоматизированное развертывание личного облака с офисным пакетом на базе Proxmox VE без необходимости иметь «белый» статический IP-адрес дома. 

Входящий трафик принимается на внешнем VPS, пробрасывается на уровне L4 через `rinetd` внутрь защищенной mesh-сети **NetBird** прямо на локальный LXC-контейнер, где **Caddy** автоматически выписывает SSL-сертификаты Let's Encrypt и маршрутизирует запросы в **Nextcloud** и **OnlyOffice**.

---

## 🏗 Архитектура сети

```text
[ Интернет ] 
     │ (HTTP/HTTPS: 80, 443)
     ▼
[ Внешний VPS (NetBird + rinetd) ] ──▶ Проброс L4 TCP-трафика в VPN-туннель
     │
     ▼ (Сеть NetBird: 100.88.68.90)
[ Proxmox VE -> LXC (docker-cloud-srv) ]
     │
     ▼
[ Caddy Reverse Proxy ] ──▶ Авто-SSL (Let's Encrypt)
     ├──▶ cloud.72cat.mooo.com  ──▶ Nextcloud (MariaDB)
     └──▶ office.72cat.mooo.com ──▶ OnlyOffice Document Server
```

---

## 📂 Структура репозитория

```text
homelab-nextcloud-infra/
├── .gitignore                 # Исключение реальных паролей (.env) и локальных данных
├── README.md                  # Документация проекта
├── proxmox/
│   └── create-lxc.sh          # Скрипт создания LXC и проброса TUN на хосте Proxmox
└── lxc/
    ├── setup-stack.sh         # Развертывание Docker, NetBird, Caddy и Nextcloud внутри LXC
    └── .env.example           # Шаблон переменных окружения и секретов
```

---

## 🚀 Пошаговое развертывание

### Шаг 1. Настройка внешнего VPS (NetBird + rinetd)
> ⚠️ **Важно:** На внешнем VPS **обязательно должен быть установлен и подключен клиент NetBird**, чтобы VPS и домашний LXC находились в одной виртуальной сети и видели друг друга по внутренним IP (`100.x.x.x`).

1. **Установите NetBird на VPS и подключите его к вашей сети:**
   ```bash
   curl -fsSL https://netbird.io | sh
   sudo netbird up --setup-key "ВАШ_КЛЮЧ_NETBIRD"
   ```

2. **Установите `rinetd` и настройте проброс портов 80 и 443 на NetBird IP домашнего контейнера:**
   ```bash
   sudo apt-get update && sudo apt-get install -y rinetd

   # Замените 100.88.68.90 на актуальный NetBird IP вашего LXC-контейнера
   echo "0.0.0.0 80  100.88.68.90 80" | sudo tee -a /etc/rinetd.conf
   echo "0.0.0.0 443 100.88.68.90 443" | sudo tee -a /etc/rinetd.conf

   sudo systemctl restart rinetd
   ```

3. **Проверьте связность с VPS до домашнего LXC (после выполнения Шага 3):**
   ```bash
   ping -c 3 100.88.68.90
   ```

---

### Шаг 2. Создание LXC-контейнера (на хосте Proxmox VE)
Зайдите в консоль гипервизора Proxmox, при необходимости поправьте параметры сети и имя шаблона в скрипте `proxmox/create-lxc.sh`, после чего запустите его:

```bash
chmod +x proxmox/create-lxc.sh
./proxmox/create-lxc.sh
```
*Скрипт автоматически создаст непривилегированный контейнер с включенным `nesting=1` (для работы Docker) и пробросит устройство `/dev/net/tun` (для работы NetBird).*

---

### Шаг 3. Развертывание стека (внутри LXC)
Войдите в созданный контейнер (`pct enter 100`), склонируйте репозиторий и подготовьте файл с секретами:

```bash
mkdir -p /opt/nextcloud-stack && cd /opt/nextcloud-stack

# Скопируйте шаблон переменных и заполните своими паролями
cp /путь_к_репозиторию/lxc/.env.example .env
nano .env
```
> 💡 **Совет:** Сгенерировать надежные пароли и `JWT_SECRET` можно командой `openssl rand -hex 24`.

Запустите скрипт инициализации, передав ваш ключ подключения NetBird через переменную окружения (чтобы не оставлять его в истории команд bash):

```bash
NETBIRD_SETUP_KEY="ВАШ_КЛЮЧ_NETBIRD" bash /путь_к_репозиторию/lxc/setup-stack.sh
```

---

### Шаг 4. Связывание Nextcloud и OnlyOffice
После завершения работы скрипта и выпуска SSL-сертификатов:
1. Откройте в браузере `https://example.com` и авторизуйтесь под учетной записью администратора из `.env`.
2. Перейдите в раздел **Приложения (Apps)** -> **Интеграция (Integration)** и установите официальный коннектор **ONLYOFFICE**.
3. Перейдите в **Настройки администрирования** -> **ONLYOFFICE** и укажите:
   * **Адрес ONLYOFFICE Docs:** `https://example.com`
   * **Секретный ключ (JWT):** значение `JWT_SECRET` из вашего файла `.env`.
4. Нажмите **Сохранить** — в системе появятся кнопки создания текстовых документов, таблиц и презентаций.

---

## 🛠 Полезные команды для обслуживания

* **Просмотр логов Caddy (проверка выпуска SSL):**
  ```bash
  docker compose -f /opt/nextcloud-stack/docker-compose.yml logs -f caddy
  ```
* **Проверка статуса туннеля NetBird:**
  ```bash
  netbird status
  ```
* **Выполнение OCC-команд Nextcloud:**
  ```bash
  docker compose -f /opt/nextcloud-stack/docker-compose.yml exec -u www-data nextcloud-app php occ status
  ```
