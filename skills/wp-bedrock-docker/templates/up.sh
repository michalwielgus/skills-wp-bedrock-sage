#!/usr/bin/env bash
#
# One-command project boot: env → local domain ({branch}.{repo}.local) → proxy
# → containers → composer installs → DB import → assets → URL report.
#
# Usage:
#   bin/up.sh                                  # boot everything (dev server: `yarn dev` on the host)
#   bin/up.sh --app-port 8090 --vite-port 5180 # override ports (persisted to .env)
#   bin/up.sh --host moje.example.test         # pin a custom domain (persisted)
#   bin/up.sh --tld test                       # TLD for the derived domain (default: test)
#   BUILD=1 bin/up.sh                          # additionally run a production asset build
#
# Idempotent — safe to run on every start. macOS bash 3.2 compatible.

set -euo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

# --- 0. args --------------------------------------------------------------------
ARG_APP_PORT='' ARG_VITE_PORT='' ARG_HOST='' ARG_TLD=''
while [ $# -gt 0 ]; do
  case "$1" in
    --app-port)  ARG_APP_PORT="$2";  shift 2 ;;
    --vite-port) ARG_VITE_PORT="$2"; shift 2 ;;
    --host)      ARG_HOST="$2";      shift 2 ;;
    --tld)       ARG_TLD="$2";       shift 2 ;;
    *) echo "✖ Unknown option: $1 (see header of $0)"; exit 1 ;;
  esac
done

# --- helpers -------------------------------------------------------------------
set_env() { # set_env KEY VALUE — create or replace KEY in .env
  if grep -q "^$1=" .env; then
    sed -i '' "s|^$1=.*|$1='$2'|" .env
  else
    printf "%s='%s'\n" "$1" "$2" >> .env
  fi
}

# --- 1. .env -------------------------------------------------------------------
if [ ! -f .env ]; then
  cp .env.example .env
  printf "APP_KEY='base64:%s'\n" "$(openssl rand -base64 32)" >> .env
  for key in AUTH_KEY SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY AUTH_SALT SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT; do
    printf "%s='%s'\n" "$key" "$(openssl rand -base64 48 | tr -d '\n=+/')" >> .env
  done
  echo "→ .env created from .env.example (APP_KEY + salts generated)"
fi

# apply CLI overrides (persisted, so next runs keep them)
[ -n "$ARG_APP_PORT" ]  && set_env APP_PORT "$ARG_APP_PORT"
[ -n "$ARG_VITE_PORT" ] && set_env VITE_PORT "$ARG_VITE_PORT"
[ -n "$ARG_TLD" ]       && set_env APP_TLD "$ARG_TLD"
if [ -n "$ARG_HOST" ]; then
  set_env APP_HOST "$ARG_HOST"
  set_env APP_HOST_PINNED "1"
  set_env APP_SLUG "$(printf '%s' "$ARG_HOST" | tr -c 'a-zA-Z0-9-' '-')"
  sed -i '' "s|^WP_HOME=.*|WP_HOME='http://${ARG_HOST}'|" .env
fi

# shellcheck disable=SC1091
source .env
THEME_NAME="${THEME_NAME:-main}"
DB_NAME="${DB_NAME:-wordpress}"
DB_USER="${DB_USER:-wordpress}"
DB_PASSWORD="${DB_PASSWORD:-wordpress}"
APP_PORT="${APP_PORT:-8080}"

# --- 2. local domain: {branch}.{repo}.test — FOLLOWS the git branch ---------------
# .test, NOT .local — macOS routes *.local to mDNS/Bonjour (5s timeouts,
# ERR_NAME_NOT_RESOLVED, conflicts with LocalWP). Override via APP_TLD if needed.
# Pin a fixed domain with `bin/up.sh --host ...` (sets APP_HOST_PINNED=1).
APP_TLD="${APP_TLD:-test}"
BRANCH="$(git rev-parse --abbrev-ref HEAD 2>/dev/null | tr '/' '-')" || true
BRANCH="${BRANCH:-main}"
ORIGIN="$(git config --get remote.origin.url 2>/dev/null)" || true
if [ -n "${ORIGIN:-}" ]; then REPO="$(basename "$ORIGIN" .git)"; else REPO="$(basename "$PWD")"; fi
EXPECTED_HOST="${BRANCH}.${REPO}.${APP_TLD}"

OLD_WP_HOME=''
if [ -z "${APP_HOST:-}" ]; then
  APP_HOST="$EXPECTED_HOST"
  echo "→ domain: http://${APP_HOST}"
elif [ "$APP_HOST" != "$EXPECTED_HOST" ] && [ "${APP_HOST_PINNED:-0}" != "1" ]; then
  echo "→ branch changed: ${APP_HOST} → ${EXPECTED_HOST} (DB URLs will be rewritten)"
  OLD_WP_HOME="http://${APP_HOST}"
  APP_HOST="$EXPECTED_HOST"
fi
APP_SLUG="$(printf '%s' "${BRANCH}-${REPO}" | tr -c 'a-zA-Z0-9-' '-')"
set_env APP_HOST "$APP_HOST"
set_env APP_SLUG "$APP_SLUG"
# literal value — ${APP_HOST} interpolation would break when APP_HOST is defined later in the file
sed -i '' "s|^WP_HOME=.*|WP_HOME='http://${APP_HOST}'|" .env

# --- 2a. project docs: CLAUDE.md + guidelines (snapshots of the global set) --------
if [ ! -f CLAUDE.md ] && [ -f "$HOME/.claude/templates/CLAUDE-wp-sage.md" ]; then
  sed -e "s|<theme-name>|${THEME_NAME}|g" \
      -e "s|<https://project.test>|http://${APP_HOST}|g" \
      "$HOME/.claude/templates/CLAUDE-wp-sage.md" > CLAUDE.md
  echo "→ CLAUDE.md created from the global template"
fi
if [ ! -d .claude/guidelines ] && ls "$HOME"/.claude/guidelines/wp-sage-*.md >/dev/null 2>&1; then
  mkdir -p .claude/guidelines
  cp "$HOME"/.claude/guidelines/wp-sage-*.md .claude/guidelines/
  echo "→ .claude/guidelines/ copied (project-local snapshot)"
fi

# --- 3. reverse proxy on :80 (Host-header routing) -------------------------------
# ALWAYS resolve the proxy network from whoever actually publishes :80 — a stale
# PROXY_NETWORK (e.g. runner LB started/stopped since last run) causes 504s,
# because traefik sees the labels but can't reach the container's network.
LB_CONTAINER="$(docker ps --filter publish=80 --format '{{.Names}}' | head -1)"
if [ -n "$LB_CONTAINER" ]; then
  DETECTED_NETWORK="$(docker inspect "$LB_CONTAINER" \
    --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' | awk '{print $1}')"
else
  DETECTED_NETWORK='wp-local'
fi
if [ "${PROXY_NETWORK:-}" != "$DETECTED_NETWORK" ]; then
  echo "→ proxy network: ${PROXY_NETWORK:-<none>} → ${DETECTED_NETWORK} (LB: ${LB_CONTAINER:-standalone wp-proxy})"
  PROXY_NETWORK="$DETECTED_NETWORK"
  set_env PROXY_NETWORK "$PROXY_NETWORK"
fi

if [ "$PROXY_NETWORK" = 'wp-local' ]; then
  mkdir -p "$HOME/.wp-proxy"
  if [ ! -f "$HOME/.wp-proxy/docker-compose.yml" ]; then
    cat > "$HOME/.wp-proxy/docker-compose.yml" <<'YAML'
name: wp-proxy
services:
  traefik:
    image: traefik:v3.3
    command:
      - --providers.docker=true
      - --providers.docker.exposedbydefault=false
      - --entrypoints.http.address=:80
    ports:
      - '80:80'
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
    networks:
      - wp-local
    restart: unless-stopped
networks:
  wp-local:
    name: wp-local
YAML
  fi
  docker compose -f "$HOME/.wp-proxy/docker-compose.yml" up -d >/dev/null 2>&1 \
    || echo "⚠ Could not start the standalone proxy — is another service holding port 80?"
fi

# --- 4. /etc/hosts entry (bin/hosts.sh — also runnable manually) -------------------
if [ -x bin/hosts.sh ]; then
  bin/hosts.sh "$APP_HOST" \
    || echo "⚠ /etc/hosts not updated — run manually: bin/hosts.sh"
else
  if ! grep -qE "[[:space:]]${APP_HOST}($|[[:space:]])" /etc/hosts; then
    echo "→ adding ${APP_HOST} to /etc/hosts (sudo password may be required)"
    echo "127.0.0.1 ${APP_HOST}" | sudo tee -a /etc/hosts >/dev/null \
      || echo "⚠ Could not write /etc/hosts — add manually: echo '127.0.0.1 ${APP_HOST}' | sudo tee -a /etc/hosts"
  fi
fi

# --- 4a. bin/wp wrapper (mounted into the app container as global `wp`) -----------
# Must exist BEFORE compose up — a missing bind-mount source becomes a directory.
if [ ! -f bin/wp ]; then
  printf '#!/bin/sh\nexec /app/vendor/bin/wp "$@"\n' > bin/wp
  chmod +x bin/wp
fi

# --- 5. containers (node service one-shots `yarn install`; dev = host `yarn dev`) --
echo "→ docker compose up"
docker compose up -d

# --- 6. composer install: Bedrock root + theme ------------------------------------
echo "→ composer install (bedrock)"
docker compose exec -T -w /app app composer install --no-interaction --no-progress 2>&1 | tail -1

if [ -f "web/app/themes/${THEME_NAME}/composer.json" ]; then
  echo "→ composer install (theme: ${THEME_NAME})"
  docker compose exec -T -w "/app/web/app/themes/${THEME_NAME}" app composer install --no-interaction --no-progress 2>&1 | tail -1
fi

# --- 6a. yarn install (theme) -------------------------------------------------------
# Explicit and ALWAYS on every up — the node one-shot at compose-up time runs before
# the theme exists on a fresh scaffold, so it cannot be relied on.
if [ -f "web/app/themes/${THEME_NAME}/package.json" ]; then
  echo "→ yarn install (theme: ${THEME_NAME})"
  docker compose run --rm node yarn install 2>&1 | tail -1
fi

# --- 7. DB: import when WordPress has no tables and a dump exists ------------------
TABLES="$(docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" -N \
  -e "SHOW TABLES LIKE '${DB_PREFIX:-wp_}options'" 2>/dev/null || true)"
if [ -z "$TABLES" ]; then
  if [ -f db/db.sql ] || [ -f db/db.sql.gz ] || [ -f db/db.sql.zip ]; then
    echo "→ empty database, importing dump from db/"
    bin/db-import.sh
  else
    echo "⚠ Database is empty and db/ has no dump — install WordPress:"
    echo "  docker compose exec -w /app app vendor/bin/wp core install --url=http://${APP_HOST} \\"
    echo "    --title='${APP_SLUG}' --admin_user=admin --admin_password=admin --admin_email=admin@example.com --skip-email --allow-root"
  fi
fi

# --- 7a. rewrite DB URLs after a branch/domain change --------------------------------
if [ -n "$OLD_WP_HOME" ]; then
  echo "→ search-replace: ${OLD_WP_HOME} → http://${APP_HOST}"
  docker compose exec -T -w /app app vendor/bin/wp search-replace "$OLD_WP_HOME" "http://${APP_HOST}" \
    --all-tables --skip-columns=guid --report-changed-only --allow-root 2>/dev/null | tail -1 || true
  docker compose exec -T -w /app app vendor/bin/wp cache flush --allow-root >/dev/null 2>&1 || true
fi

# --- 8. optional production build ---------------------------------------------------
if [ "${BUILD:-0}" = "1" ]; then
  echo "→ production asset build"
  docker compose run --rm node yarn build 2>&1 | tail -3
fi

# --- 9. report -----------------------------------------------------------------------
echo ""
echo "✔ Project is up:"
echo "  Front:     http://${APP_HOST}"
echo "  WP Admin:  http://${APP_HOST}/wp/wp-admin  (admin / admin unless changed)"
echo "  (port ${APP_PORT} stays published for debugging: curl -H 'Host: ${APP_HOST}' http://localhost:${APP_PORT})"
echo "  Vite dev:  yarn dev w web/app/themes/${THEME_NAME} → http://localhost:${VITE_PORT:-5173} (deps zainstalowane przez kontener node)"
case "${COMPOSE_PROFILES:-}" in *phpmyadmin*) echo "  phpMyAdmin: http://localhost:${PMA_PORT:-8083}";; esac
case "${COMPOSE_PROFILES:-}" in *rabbit*)     echo "  RabbitMQ:  http://localhost:${RABBIT_UI_PORT:-15672} (guest/guest)";; esac
case "${COMPOSE_PROFILES:-}" in *mail*)       echo "  Mailpit:   http://localhost:${MAIL_UI_PORT:-8025}";; esac
case "${COMPOSE_PROFILES:-}" in *redis*)      echo "  Redis:     localhost:${REDIS_PORT:-6379} (in-network: redis:6379)";; esac
