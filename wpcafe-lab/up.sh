#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

CONTRIB_PASS='Contrib-lab-pw-2026'

echo "[*] Building image and starting containers..."
docker compose up -d --build

ensure_core() {
  local cont="$1" i
  echo "[*] Waiting for core copy to finish in ${cont}..."
  for i in $(seq 1 180); do
    if docker exec "$cont" test -f /var/www/html/wp-admin/includes/plugin.php 2>/dev/null; then
      echo "  [ok] ${cont} core complete"
      return 0
    fi
    sleep 2
  done
  echo "  [!] ${cont} core still incomplete; forcing copy from /usr/src/wordpress"
  docker exec "$cont" sh -c 'cd /var/www/html && tar --create --file - --directory /usr/src/wordpress \
    --owner=www-data --group=www-data --exclude=./wp-config-docker.php . | tar --extract --file -' \
    && docker exec "$cont" chown -R www-data:www-data /var/www/html
  docker exec "$cont" test -f /var/www/html/wp-admin/includes/plugin.php
}

wait_http() {
  local url="$1" i code
  for i in $(seq 1 90); do
    code=$(curl -s -o /dev/null -w '%{http_code}' "$url" || true)
    if [ "$code" != "000" ] && [ "$code" != "403" ]; then
      echo "  [ok] $url -> HTTP $code"
      return 0
    fi
    sleep 2
  done
  echo "  [!] timeout waiting for $url (last HTTP $code)"
  return 1
}

echo "[*] Waiting for core copy + HTTP..."
ensure_core wp18
ensure_core wp19
wait_http "http://127.0.0.1:8018/"
wait_http "http://127.0.0.1:8019/"

echo "[*] Installing WordPress, plugins, fixtures..."
docker exec -i -e SITE_URL="http://127.0.0.1:8018" \
  -e SITE_TITLE="WPCafe LFI - 3.0.18 (vulnerable)" \
  -e CONTRIB_PASS="$CONTRIB_PASS" wp18 bash -s < setup.sh
docker exec -i -e SITE_URL="http://127.0.0.1:8019" \
  -e SITE_TITLE="WPCafe LFI - 3.0.19 (patched)" \
  -e CONTRIB_PASS="$CONTRIB_PASS" wp19 bash -s < setup.sh

echo "[*] Planting canaries..."
docker exec wp18 sh -c 'echo "<?php echo \"WPCAFE-LFI-CANARY\";" > /tmp/wpc-canary.php'
docker exec wp19 sh -c 'echo "<?php echo \"WPCAFE-LFI-CANARY\";" > /tmp/wpc-canary.php'
docker exec wp18 sh -c 'mkdir -p /var/www/html/tmp && echo "<?php echo \"WPCAFE-LFI-CANARY\";" > /var/www/html/tmp/wpc-canary.php'
docker exec wp19 sh -c 'mkdir -p /var/www/html/tmp && echo "<?php echo \"WPCAFE-LFI-CANARY\";" > /var/www/html/tmp/wpc-canary.php'

echo "[*] Canary paths:"
docker exec wp18 sh -c 'ls -l /tmp/wpc-canary.php /var/www/html/tmp/wpc-canary.php'
docker exec wp19 sh -c 'ls -l /tmp/wpc-canary.php /var/www/html/tmp/wpc-canary.php'

echo
echo "[*] Lab ready:"
echo "      wp-cafe 3.0.18 : http://127.0.0.1:8018   (container wp18)"
echo "      wp-cafe 3.0.19 : http://127.0.0.1:8019   (container wp19)"
echo "      admin       : admin / Adm1n-lab-pw-2026"
echo "      contributor : labcontrib / $CONTRIB_PASS"
