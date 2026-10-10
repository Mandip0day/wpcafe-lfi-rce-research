#!/usr/bin/env bash
set -euo pipefail
cd /var/www/html

: "${SITE_URL:?SITE_URL required}"
: "${SITE_TITLE:?SITE_TITLE required}"
: "${CONTRIB_PASS:?CONTRIB_PASS required}"

for i in $(seq 1 60); do
  [ -f wp-config.php ] && break
  sleep 1
done
if [ ! -f wp-config.php ]; then
  echo "[!] wp-config.php never appeared" >&2
  exit 1
fi

if ! wp core is-installed --allow-root 2>/dev/null; then
  wp core install --allow-root --url="$SITE_URL" --title="$SITE_TITLE" \
    --admin_user=admin --admin_password='Adm1n-lab-pw-2026' \
    --admin_email=admin@example.test --skip-email
fi
wp rewrite structure '/%postname%/' --allow-root >/dev/null 2>&1 || true

wp plugin install woocommerce --activate --allow-root
wp eval 'if ( class_exists( "WC_Install" ) ) { WC_Install::install(); }' --allow-root
wp plugin install elementor --activate --allow-root

if ! wp plugin is-active wp-cafe --allow-root 2>/dev/null; then
  wp plugin activate wp-cafe/wpcafe.php --allow-root \
    || wp plugin activate wp-cafe --allow-root
fi

if [ "$(wp option get wpc_lab_seeded --allow-root 2>/dev/null || echo 0)" != "1" ]; then
  TID=$(wp term create product_cat "Lab Menu" --slug=lab-menu --porcelain --allow-root 2>/dev/null \
        || wp term get product_cat lab-menu --field=term_id --allow-root)
  for name in "Lab Burger" "Lab Pizza"; do
    pid=$(wp post create --post_type=product --post_status=publish --post_title="$name" \
          --post_content="Lab fixture product" --porcelain --allow-root)
    wp post term set "$pid" product_type simple --allow-root
    wp post term set "$pid" product_cat "$TID" --allow-root
    wp post meta update "$pid" _regular_price 9.50 --allow-root
    wp post meta update "$pid" _price 9.50 --allow-root
    wp post meta update "$pid" _stock_status instock --allow-root
  done

  if ! wp user get labcontrib --field=ID --allow-root >/dev/null 2>&1; then
    wp user create labcontrib labcontrib@example.test --role=contributor \
      --user_pass="$CONTRIB_PASS" --display_name="Lab Contributor" --allow-root >/dev/null
  fi
  cid=$(wp user get labcontrib --field=ID --allow-root)
  wp post create --post_type=post --post_status=draft --post_author="$cid" \
    --post_name="lfi-trigger-draft" --post_title="LFI trigger draft" --allow-root >/dev/null
  wp option update wpc_lab_seeded 1 --allow-root >/dev/null 2>&1
fi

echo "--- plugins ---"
wp plugin list --allow-root --fields=name,status,version
echo "--- products ---"
wp post list --post_type=product --fields=ID,post_title,post_status --allow-root
echo "--- contributor ---"
wp user get labcontrib --allow-root --fields=ID,user_login,roles
echo "--- trigger post ---"
wp post list --post_type=post --name='lfi-trigger-draft' --fields=ID,post_status,post_author --allow-root
