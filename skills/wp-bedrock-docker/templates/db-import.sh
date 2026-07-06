#!/usr/bin/env bash
#
# Import a database dump into the RUNNING docker compose stack and rewrite
# old URLs to the local WP_HOME.
#
# Usage:
#   bin/db-import.sh                     # newest of db/db.sql|.sql.gz|.sql.zip,
#                                        # old URLs from db/replace/address.json
#   bin/db-import.sh db/other.sql.gz     # explicit dump file
#   bin/db-import.sh '' https://prod.tld # explicit old URL (skips address.json)
#
# Compatible with macOS bash 3.2. Requires the stack to be up (app + db).

set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

# shellcheck disable=SC1091
source .env

DB_NAME="${DB_NAME:-wordpress}"
DB_USER="${DB_USER:-wordpress}"
DB_PASSWORD="${DB_PASSWORD:-wordpress}"
WP_HOME="${WP_HOME:?WP_HOME missing in .env}"

# --- locate dump -------------------------------------------------------------
DUMP="${1:-}"
if [ -z "$DUMP" ]; then
  for f in db/db.sql db/db.sql.gz db/db.sql.zip; do
    if [ -f "$f" ]; then DUMP="$f"; break; fi
  done
fi
if [ -z "$DUMP" ] || [ ! -f "$DUMP" ]; then
  echo "✖ No dump found (db/db.sql, db/db.sql.gz or db/db.sql.zip)" >&2
  exit 1
fi

# --- import ------------------------------------------------------------------
echo "→ Recreating database '$DB_NAME'"
docker compose exec db mariadb -uroot -proot \
  -e "DROP DATABASE IF EXISTS \`$DB_NAME\`; CREATE DATABASE \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"

echo "→ Importing $DUMP"
case "$DUMP" in
  *.sql.gz) gunzip -c "$DUMP" | docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" ;;
  *.zip)    unzip -p "$DUMP"  | docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" ;;
  *.sql)    docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" < "$DUMP" ;;
  *)        echo "✖ Unsupported dump format: $DUMP" >&2; exit 1 ;;
esac

# --- collect old URLs ----------------------------------------------------------
# Priority: $2 argument > db/replace/address.json (production, development, other[]).
# Entries containing '%' (runner placeholders) are skipped.
OLD_URLS=""
if [ -n "${2:-}" ]; then
  OLD_URLS="$2"
elif [ -f db/replace/address.json ]; then
  OLD_URLS="$(docker compose exec -T app php -r '
    $j = json_decode(stream_get_contents(STDIN), true) ?: [];
    $urls = array_merge([$j["production"] ?? null, $j["development"] ?? null], $j["other"] ?? []);
    foreach ($urls as $u) {
      if (is_string($u) && $u !== "" && strpos($u, "%") === false) echo rtrim($u, "/"), "\n";
    }
  ' < db/replace/address.json || true)"
fi

# --- search-replace + flush ----------------------------------------------------
for OLD in $OLD_URLS; do
  if [ "$OLD" = "$WP_HOME" ]; then continue; fi
  echo "→ search-replace: $OLD → $WP_HOME"
  docker compose exec -w /app app vendor/bin/wp search-replace "$OLD" "$WP_HOME" \
    --all-tables --skip-columns=guid --report-changed-only --allow-root
done

docker compose exec -w /app app vendor/bin/wp cache flush --allow-root

# --- ensure a known local admin (prod passwords are unknown locally) -----------
WP_ADMIN_USER="${WP_ADMIN_USER:-admin}"
WP_ADMIN_PASS="${WP_ADMIN_PASS:-admin}"
if docker compose exec -T -w /app app vendor/bin/wp user get "$WP_ADMIN_USER" --field=ID --allow-root >/dev/null 2>&1; then
  docker compose exec -T -w /app app vendor/bin/wp user update "$WP_ADMIN_USER" \
    --user_pass="$WP_ADMIN_PASS" --allow-root >/dev/null
else
  docker compose exec -T -w /app app vendor/bin/wp user create "$WP_ADMIN_USER" "dev@example.com" \
    --role=administrator --user_pass="$WP_ADMIN_PASS" --allow-root >/dev/null
fi

echo "✔ Done: $DUMP imported, site at $WP_HOME"
echo "✔ WP admin: ${WP_HOME}/wp/wp-admin — login: ${WP_ADMIN_USER} / ${WP_ADMIN_PASS}"
