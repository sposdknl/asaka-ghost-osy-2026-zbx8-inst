#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

DB_NAME=zabbix
DB_USER=zabbix
SECRET_FILE=/root/.zabbix_db_password
ZBX_SERVER_NAME="${ZBX_SERVER_NAME:-Zabbix}"

# --- Heslo: z prostředí, jinak ze souboru, jinak vygenerovat ---
if [ -n "${ZBX_DB_PASSWORD:-}" ]; then
  DB_PASS="$ZBX_DB_PASSWORD"
elif [ -f "$SECRET_FILE" ]; then
  DB_PASS="$(cat "$SECRET_FILE")"
else
  DB_PASS="$(openssl rand -hex 16)"
fi
umask 077
printf '%s' "$DB_PASS" > "$SECRET_FILE"

# --- 1. Oficiální repozitář Zabbix 8.0 ---
if ! dpkg -s zabbix-release >/dev/null 2>&1; then
  apt-get update
  apt-get install -y wget ca-certificates
  wget -q -O /tmp/zabbix-release.deb \
    https://repo.zabbix.com/zabbix/8.0/release/debian/pool/main/z/zabbix-release/zabbix-release_latest+debian13_all.deb
  dpkg -i /tmp/zabbix-release.deb
fi
apt-get update

# --- 2. Balíčky ---
apt-get install -y mariadb-server \
  zabbix-server-mysql zabbix-frontend-php zabbix-apache-conf \
  zabbix-sql-scripts zabbix-agent2

systemctl enable --now mariadb

# --- 3. Databáze a uživatel (idempotentně) ---
mysql <<SQL
CREATE DATABASE IF NOT EXISTS ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
ALTER USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
SQL

# --- 4. Import schématu právě jednou ---
TABLES=$(mysql -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}'")
if [ "$TABLES" -eq 0 ]; then
  mysql -e "SET GLOBAL log_bin_trust_function_creators = 1;"
  zcat /usr/share/zabbix/sql-scripts/mysql/server.sql.gz \
    | mysql --default-character-set=utf8mb4 -u"${DB_USER}" -p"${DB_PASS}" "${DB_NAME}"
  mysql -e "SET GLOBAL log_bin_trust_function_creators = 0;"
fi

# --- 5. Konfigurace serveru ---
if grep -q '^# *DBPassword=' /etc/zabbix/zabbix_server.conf || grep -q '^DBPassword=' /etc/zabbix/zabbix_server.conf; then
  sed -i "s|^#\? *DBPassword=.*|DBPassword=${DB_PASS}|" /etc/zabbix/zabbix_server.conf
else
  echo "DBPassword=${DB_PASS}" >> /etc/zabbix/zabbix_server.conf
fi

# --- 6. Frontend: zabbix.conf.php bez wizardu ---
sed -e "s|__DB_PASS__|${DB_PASS}|g" \
    -e "s|__SERVER_NAME__|${ZBX_SERVER_NAME}|g" \
    /vagrant/provision/zabbix.conf.php.tpl > /etc/zabbix/web/zabbix.conf.php
chown www-data:www-data /etc/zabbix/web/zabbix.conf.php
chmod 640 /etc/zabbix/web/zabbix.conf.php

# --- 7. Služby ---
systemctl enable zabbix-server zabbix-agent2 apache2 mariadb
systemctl restart mariadb zabbix-server zabbix-agent2 apache2

for s in mariadb zabbix-server zabbix-agent2 apache2; do
  systemctl is-active --quiet "$s" || { echo "Služba $s neběží" >&2; exit 1; }
done
echo "Hotovo: http://127.0.0.1:8080/zabbix"