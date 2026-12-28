---
name: wp-bedrock-docker
description: Use when spawning a new WordPress project on Bedrock + Sage 11 with Docker, setting up a local Docker environment for an existing Bedrock project, importing a database dump from db/ (db.sql, db.sql.gz, db.sql.zip), or when a Bedrock/Sage dev stack (nginx, PHP-FPM, MariaDB, Vite HMR) is needed without custom-built images.
---

# Bedrock + Sage 11 on Docker (public images only)

## Overview

Spawns a complete WordPress project — Bedrock + Sage 11 theme — using **only public Docker images**, no Dockerfile, no custom runner. Host needs nothing but Docker (no PHP/composer/node).

Images (all multi-arch amd64/arm64, verified 2026-07):

| Service | Image | Why |
|---|---|---|
| app (nginx + PHP-FPM + composer) | `webdevops/php-nginx:${PHP_VERSION}-alpine` | Full WP extension set (mysqli, gd, intl, exif, redis…), composer inside — also used for `create-project`, so the lock always matches the runtime PHP |
| db | `mariadb:11` | Official, has `healthcheck.sh` |
| node (Vite) | `node:22-alpine` | Dependency installs / builds (pnpm via corepack); dev server runs on the host |
| mail (optional) | `axllent/mailpit` | SMTP catcher, UI on :8025 |
| redis (optional) | `redis:7-alpine` | For Acorn/illuminate cache |

**Do NOT use `serversideup/php`** — its fpm-nginx image lacks `mysqli`, `gd`, `intl`, `exif` (WP shows "Requirements Not Met"); adding extensions requires a custom build.

wp-cli comes from composer (`wp-cli/wp-cli-bundle`, dev dep) — no separate wp-cli container fighting over file ownership.

## Spawn procedure (tested end-to-end)

Placeholders: `<project>` = project/dir name, `<theme>` = theme directory name.

### 1. Bedrock

Run `create-project` with **the same webdevops image that will serve the app** (it ships composer) — never with `composer:2`. This makes `composer.lock` resolve against the exact runtime PHP, so there is no version drift to detect or fix, ever. The version lives in ONE place: `PHP_VERSION` in `.env` (compose interpolates the image tag from it). Default `8.4`; do NOT bump it just because a newer PHP exists — bump only when the project needs it, verifying the tag first (`docker manifest inspect webdevops/php-nginx:<v>-alpine`).

```bash
mkdir <project> && cd <project>
docker run --rm -v "$PWD":/app -w /app webdevops/php-nginx:8.4-alpine \
  composer create-project roots/bedrock . --no-interaction
```

### 2. Compose + env

Copy from this skill's `templates/` into the project root:

- `docker-compose.yml`
- `.env.example` → `.env`
- `db-import.sh` → `bin/db-import.sh` + `chmod +x` (**always add this** — DB import/replace helper, see the import section)
- `up.sh` → `bin/up.sh` + `chmod +x` (**always add this** — one-command boot, see below)
- `wp` → `bin/wp` + `chmod +x` (**always add this** — mounted into the app container as global `wp`; required by the theme's `post-autoload-dump`)
- `hosts.sh` → `bin/hosts.sh` + `chmod +x` (**always add this** — adds the domain to `/etc/hosts`; up.sh calls it, and the user runs it manually when the sudo prompt was unavailable)

Set `THEME_NAME` in `.env`, generate the Acorn `APP_KEY` and WP salts:

```bash
printf "APP_KEY='base64:%s'\n" "$(openssl rand -base64 32)" >> .env
for key in AUTH_KEY SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY AUTH_SALT SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT; do
  printf "%s='%s'\n" "$key" "$(openssl rand -base64 48 | tr -d '\n=+/')" >> .env
done
```

(`APP_KEY` rotation later: `wp acorn key:generate` writes into the Bedrock root `.env` — verified — but only replaces an **unquoted** `APP_KEY=` line; with `APP_KEY=''` it leaves trailing quote garbage. The openssl line above is the reliable spawn-time path.)

Compose interpolates `THEME_NAME`/`APP_PORT`/`COMPOSE_PROFILES` from the same `.env` Bedrock uses.

```bash
docker compose up -d app db
curl -sI http://localhost:8080   # expect 302 → /wp/wp-admin/install.php
```

### 3. wp-cli + WordPress install

```bash
printf 'path: web/wp\n' > wp-cli.yml
docker compose exec -w /app app composer require --dev wp-cli/wp-cli-bundle --no-interaction
# run bin/up.sh once first — it derives APP_HOST ({branch}.{repo}.test) and sets WP_HOME;
# then install directly on the domain (no search-replace needed later):
docker compose exec -w /app app vendor/bin/wp core install \
  --url="http://$(grep '^APP_HOST' .env | cut -d"'" -f2)" --title="<project>" \
  --admin_user=admin --admin_password=admin --admin_email=admin@example.com \
  --skip-email --allow-root
```

Verify: `curl -s -o /dev/null -w '%{http_code}' http://localhost:8080` → `200`.

### 4. Composer repositories & standard plugins

Fresh Bedrock ships only `repo.wp-packages.org` — add wpackagist (and the ACF connect repo when ACF Pro is needed, see below), or `wpackagist-plugin/*` requires fail with "could not be found in any version":

```bash
docker compose exec -w /app app composer config repositories.wpackagist \
  '{"type":"composer","url":"https://wpackagist.org","only":["wpackagist-plugin/*","wpackagist-theme/*"]}'
```

`composer create-project`/`composer install` generate the full tree: `vendor/`, `web/wp/` (core), `web/app/plugins/` (composer-managed, gitignored), `web/app/mu-plugins/`. The standard plugin set (mirror of existing projects — trim per project):

```bash
docker compose exec -w /app app composer require --no-interaction \
  wpackagist-plugin/svg-support wpackagist-plugin/sierotki \
  wpackagist-plugin/contact-form-7 wpackagist-plugin/taxonomy-terms-order \
  wpackagist-plugin/duplicate-page wpackagist-plugin/wordpress-seo \
  wpackagist-plugin/crop-thumbnails wpackagist-plugin/wp-mail-smtp
```

### 5. Sage 11 theme

```bash
docker compose exec -w /app app composer create-project roots/sage web/app/themes/<theme> --no-interaction
```

Patch `web/app/themes/<theme>/vite.config.js` — **three mandatory changes**:

1. `base` ships hardcoded as `'/app/themes/sage/public/build/'` → replace `sage` with `<theme>`.
2. **Delete** Sage's `if (! process.env.APP_URL) { … 'http://example.test' }` block — APP_URL comes from the Bedrock `.env` (otherwise host-side `pnpm dev` banners show `example.test`).
3. Read the Bedrock root `.env` via `loadEnv` — not just `process.env` — so a host-side `pnpm dev` (where shell env is unset) picks the project's port and URL:

```js
import { loadEnv } from 'vite'

const env = loadEnv(process.env.NODE_ENV ?? 'development', '../../../..', '')
const vitePort = Number(env.VITE_PORT ?? process.env.VITE_PORT ?? 5173)
process.env.APP_URL = env.WP_HOME ?? process.env.APP_URL ?? 'http://example.test'

// inside defineConfig:
server: {
  host: '0.0.0.0',
  port: vitePort,
  strictPort: true,
  cors: true,
  origin: `http://localhost:${vitePort}`,
  hmr: { host: 'localhost' },
},
```

### 5a. Theme baseline: TypeScript + Livewire 4 — part of EVERY spawn

Fresh Sage ships **empty** `resources/js/app.js`/`editor.js` and no Livewire. The spawn is NOT complete while `resources/js/app.js` exists — apply the baseline now, before the first build:

```bash
THEME=web/app/themes/<theme>
TPL=../wp-sage-boilerplate/templates   # sibling of this skill — resolve relative to this SKILL.md's directory

rm "$THEME/resources/js/app.js" "$THEME/resources/js/editor.js"
mkdir -p "$THEME/resources/js/types" "$THEME/resources/js/alpineModules" "$THEME/resources/js/alpineExtensions"
cp "$TPL/app.ts" "$THEME/resources/js/"          # Alpine plugins + asyncAlias + Livewire.start()
cp "$TPL/editor.ts" "$THEME/resources/js/"
cp "$TPL/livewire.d.ts" "$THEME/resources/js/types/"
cp "$TPL/tsconfig.json" "$THEME/"

docker compose exec -w /app/$THEME app composer require livewire/livewire:^4.0 --no-interaction

# Acorn package discovery must run after every autoload dump (requires bin/wp in the container):
docker compose exec -w /app/$THEME app composer config scripts.post-autoload-dump \
  --json '["Roots\\Acorn\\ComposerScripts::postAutoloadDump", "wp acorn package:discover --ansi --allow-root"]'

# pnpm is the default package manager; a stray package-lock.json must be deleted
rm -f "$THEME/package-lock.json"
docker compose run --rm node pnpm add alpinejs @alpinejs/collapse @alpinejs/focus async-alpine
docker compose run --rm node pnpm add -D typescript typescript-eslint eslint @wordpress/dom-ready
```

Then wire it up (details in **wp-sage-boilerplate** → "Livewire 4 wiring"):

- `vite.config.js`: `input` entries `.js` → `.ts`; `resolve.alias` += `livewire: '/vendor/livewire/livewire/dist/livewire.esm.js'`.
- `functions.php`: `Application::configure()->withProviders([...])->withRouting(wordpress: true)->boot();`
- `layouts/app.blade.php`: `@vite(['resources/css/app.css', 'resources/js/app.ts'])`, `@livewireStyles` in head, `@livewireScriptConfig` before `wp_footer()` (never `@livewireScripts` — the ESM bundle in `app.ts` already boots Livewire/Alpine).

Verify before moving on: `docker compose run --rm node pnpm exec tsc --noEmit` passes and no `resources/js/*.js` entries remain.

### 6. Assets + activation

**`pnpm install` is a mandatory scaffold step** — run it explicitly after the theme
exists (the node one-shot at compose-up time ran before the theme was created, so it
installed nothing; `pnpm add` in step 5a covers it only as a side effect):

```bash
docker compose run --rm node pnpm install
```

Production-style build (one-off):

```bash
docker compose run --rm node pnpm build
```

Dev server (HMR): `pnpm dev` on the host in the theme dir, container fallback
`docker compose run --rm -p ${VITE_PORT}:${VITE_PORT} node pnpm dev`.

Activate and verify:

```bash
docker compose exec -w /app app vendor/bin/wp theme activate <theme> --allow-root
curl -s http://localhost:8080 | grep "themes/<theme>"   # dev: localhost:5173 URLs; build: public/build/assets
```

### 7. Git

Bedrock's shipped `.gitignore` already covers `.env`, `vendor/`, `web/wp/`, `web/app/plugins/*`, `auth.json` (verified); Sage ships its own for `node_modules`/`public/build`. Initialize with the gitmoji convention:

```bash
git init && git add -A && git commit -m "🎉 Initial commit"
```

### 8. Finish: `bin/up.sh` + verification

End every scaffold by running the boot script — it starts ALL services (including the `node` one-shot that runs `pnpm install`), syncs the domain, and prints the URL report:

```bash
bin/up.sh
```

Then snapshot the project docs from the sibling **wp-sage-guidelines** skill (resolve `GDL` relative to this SKILL.md's directory; skip with a notice if that skill is not installed):

```bash
GDL=../wp-sage-guidelines
sed -e "s|<theme-name>|<theme>|g" -e "s|<https://project.test>|http://<APP_HOST from .env>|g" \
    "$GDL/templates/CLAUDE-wp-sage.md" > CLAUDE.md
mkdir -p .claude/guidelines && cp "$GDL"/references/wp-sage-*.md .claude/guidelines/
```

The scaffold is NOT complete until all of these hold:

- `test -d web/app/themes/<theme>/node_modules` (pnpm install actually ran)
- `test -f web/app/themes/<theme>/pnpm-lock.yaml && ! test -f web/app/themes/<theme>/package-lock.json`
- `CLAUDE.md` exists in the project root and `.claude/guidelines/` holds the wp-sage guidelines (snapshot step above); fill the remaining CLAUDE.md placeholders (multisite, project notes) — commit both now, since step 7 ran before they existed
- front returns 200 on the domain (curl with `--resolve` if the hosts entry needs the user's sudo)
- the reply to the user ends with the URL report incl. WP admin credentials

### 9. Theme conventions

Continue with the **wp-sage-boilerplate** skill (composer/npm packages, base abstractions) and **wp-sage-blocks** for blocks. Acorn commands run as `docker compose exec -w /app app vendor/bin/wp acorn <cmd> --allow-root` (verified: `optimize:clear`, `acf:cache`).

## ACF Pro (private repo, no custom image needed)

`composer.json` repositories += `{"type": "composer", "url": "https://connect.advancedcustomfields.com"}`, then `auth.json` in project root (gitignored):

```json
{
  "http-basic": {
    "connect.advancedcustomfields.com": {
      "username": "<ACF_PRO_LICENSE_KEY>",
      "password": "http://localhost:8080"
    }
  }
}
```

`docker compose exec -w /app app composer require wpengine/advanced-custom-fields-pro`.

## Optional services (compose profiles)

The template defines optional services behind [compose profiles](https://docs.docker.com/compose/profiles/). Ask which are needed (or take them from the request) and set in `.env`:

```dotenv
COMPOSE_PROFILES='redis,phpmyadmin'   # any of: redis, rabbit, phpmyadmin, mail
```

Then a plain `docker compose up -d` starts them alongside the core stack (or one-off: `docker compose --profile rabbit up -d`).

| Profile | Image | In-network host | Host URL / port |
|---|---|---|---|
| `redis` | `redis:7-alpine` | `redis:6379` | `localhost:${REDIS_PORT}` |
| `rabbit` | `rabbitmq:4-management-alpine` | `rabbit:5672` | UI `http://localhost:${RABBIT_UI_PORT}` (guest/guest) |
| `phpmyadmin` | `phpmyadmin` | — | `http://localhost:${PMA_PORT}` (auto-login from DB env) |
| `mail` | `axllent/mailpit` | SMTP `mail:1025` | UI `http://localhost:${MAIL_UI_PORT}` |

Theme wiring: redis → `illuminate/redis` + `predis/predis` with host `redis`; mail → point the SMTP plugin at `mail:1025`, no auth/TLS.

## Report URLs after boot

After `docker compose up -d` succeeds (verify each with curl first), end your reply with a URL summary so the user can click straight in — include only what is actually running. **The WP Admin row with working login/password is mandatory**: fresh spawn → the credentials passed to `wp core install` (`admin` / `admin`); imported DB → the local admin that `bin/db-import.sh` sets up (`admin` / `admin` by default, override with `WP_ADMIN_USER`/`WP_ADMIN_PASS` env). Never report credentials you haven't verified against the running site (`curl -s -o /dev/null -w '%{http_code}' -d 'log=admin&pwd=admin' <WP_HOME>/wp/wp-login.php` → `302` = valid, `200` = rejected).

```
| Co | URL / host | Login |
|---|---|---|
| Front | http://main.projekt.test | — |
| WP Admin | http://main.projekt.test/wp/wp-admin | admin / admin (fresh spawn) |
| Vite dev | http://localhost:5173 | — |
| phpMyAdmin | http://localhost:8083 | auto (db creds) |
| RabbitMQ UI | http://localhost:15672 | guest / guest |
| Mailpit | http://localhost:8025 | — |
| Redis | localhost:6379 (in-network: redis:6379) | — |
```

## Local domains: `{branch}.{repo}.test`

Every project is reachable at `http://{branch}.{repo}.test` (e.g. `main.radex-wordpress.test`) via a Traefik reverse proxy on `:80` routing by Host header — no port juggling for day-to-day use.

**TLD is `.test`, never `.local`** — macOS routes all `*.local` lookups to mDNS/Bonjour (`scutil --dns` shows `options: mdns`, 5s timeout), which yields `ERR_NAME_NOT_RESOLVED`/hangs in browsers, and LocalWP squats `.local` hosts entries too. `.test` is RFC-reserved for exactly this. Override per project with `--tld`/`APP_TLD` if truly needed.

`bin/up.sh` sets it all up automatically:

1. Derives `APP_HOST` from git (`branch` slugified, `repo` from origin URL or dir name), persists `APP_HOST`/`APP_SLUG` in `.env`, rewrites `WP_HOME` to the **literal** domain URL (never `${APP_HOST}` interpolation — phpdotenv resolves sequentially, and a var appended later in the file comes out empty).
2. Picks the proxy: an existing `runner_core_lb` network (Develtio runner's traefik, `exposedByDefault: false`) if present, else spins a standalone `traefik:v3` at `~/.wp-proxy/` publishing `:80` on the `wp-local` network. Stored as `PROXY_NETWORK` in `.env`.
3. Ensures `127.0.0.1 {host}` in `/etc/hosts` via `bin/hosts.sh` (interactive sudo prompt; non-fatal when no TTY — agent-driven runs print a warning, and the user runs `bin/hosts.sh` manually once).

**Herd/Valet caveat:** those tools install `/etc/resolver/test` (`nameserver 127.0.0.1`) and resolve `*.test` via their own dnsmasq. When that dnsmasq is **not running** (Herd stopped), every `*.test` lookup NOT present in `/etc/hosts` hangs (~30s spinner) and dies with `ERR_NAME_NOT_RESOLVED` — while runner/hosts-listed domains keep working, which makes it look random. `/etc/hosts` entries take precedence over `/etc/resolver`, so the up.sh hosts step fixes it unconditionally; alternatively a running Herd resolves all `*.test` → 127.0.0.1 for free (but its nginx may fight the proxy for port 80).

The compose template carries the wiring: app service joins `default` + external `${PROXY_NETWORK}` and has traefik labels — `traefik.enable`, **`traefik.docker.network=${PROXY_NETWORK}`** (required with multiple networks, otherwise traefik picks the wrong container IP → 504), `Host()` rule named by `${APP_SLUG}`, `entrypoints=http`, service port 80.

Notes:

- Fresh spawns: set `APP_HOST` (run `bin/up.sh` once) **before** `wp core install` and pass `--url=http://{host}` — no search-replace needed later.
- Switching an existing project to a domain: content URLs still point at the old address — `bin/db-import.sh` (re-import) or `wp search-replace 'http://localhost:8080' 'http://{host}' --all-tables --skip-columns=guid --allow-root`.
- After the switch, `http://localhost:{APP_PORT}` canonical-redirects away (WordPress, port stripped) — the published port is for debugging with an explicit Host header only.
- Branch switches change the derived host: clear `APP_HOST`/`APP_SLUG` in `.env` and re-run `bin/up.sh` (new hosts entry + router), or pin `APP_HOST` manually if one domain per project is preferred.
- Vite stays on `localhost:{VITE_PORT}` (CORS is enabled; the page on the domain loads HMR from localhost just fine).

## One-command boot: `bin/up.sh`

Daily driver for starting any project (fresh or cloned). Copy from `templates/up.sh`, keep it in the repo.

Flags (all persisted to `.env`, so they stick for future runs): `--app-port 8090`, `--vite-port 5180`, `--host custom.domain.test`, `--tld test`; plus `BUILD=1` env for a production asset build.

What it does, in order (idempotent):

1. Creates `.env` from `.env.example` if missing (generates `APP_KEY` + salts).
2. Derives the domain from the current git branch and **keeps it in sync** — after a branch switch the next `bin/up.sh` moves the domain (`main.x.test` → `feature-y.x.test`), updates `WP_HOME`, adds the hosts entry, and search-replaces old URLs in the DB. `--host` pins a fixed domain (`APP_HOST_PINNED=1`).
3. `docker compose up -d` — the `node` service one-shots `pnpm install` (no ports published, so it never fights the host dev server).
4. `composer install` in the Bedrock root **and** in the theme (containers have composer — nothing needed on the host).
5. **`pnpm install` in the theme, explicitly, on every run** (`docker compose run --rm node pnpm install`) — the node one-shot in step 3 runs before the theme exists on a fresh scaffold, so this step is the reliable one.
6. If the database has no WP tables: imports `db/db.sql*` via `bin/db-import.sh`, or prints the `wp core install` command when there's no dump.
7. `BUILD=1 bin/up.sh` additionally runs a production asset build (`docker compose run --rm node pnpm build`).
8. Prints the URL report (front, admin + credentials, Vite, enabled profile services).

Existing theme with a `yarn.lock` or `package-lock.json`: keep its manager. Replace `pnpm` with it in `docker-compose.yml` (`command`) and `bin/up.sh`, and in the commands below (npm needs `npm run dev`, `npm run build`, `npx tsc`); do not migrate the lockfile as a side effect.

Host and container swap `node_modules` between their platforms: `pnpm install` and `pnpm build` rebuild it on their own, `pnpm add` stops with "Unexpected store location". Run `pnpm install` on the same side first, then `pnpm add`.

Dev server: **`pnpm dev` on the host** (deps already installed by the node service; `vite.config.js` reads `VITE_PORT` from the Bedrock `.env` via loadEnv). Container fallback: `docker compose run --rm -p 5173:5173 node pnpm dev`.

## Existing project: auto-import a database dump

Convention: dump lives in `db/` at the project root (`db/db.sql`, `db/db.sql.gz`; some projects keep environment URLs in `db/replace/address.json`). The compose template mounts `./db:/docker-entrypoint-initdb.d:ro` — the mariadb entrypoint imports `*.sql`, `*.sql.gz`, `*.sql.xz`, `*.sql.zst` automatically **on first init only** (empty volume).

```bash
# .zip is NOT supported by the mariadb entrypoint — unpack next to it first:
unzip -p db/db.sql.zip > db/db.sql

docker compose up -d app db          # first start = import runs before healthy
```

Boot order is handled by `depends_on: service_healthy` + `start_period` in the healthcheck — for dumps over ~500 MB raise `start_period` so the check doesn't give up mid-import.

After import (existing content points at the old domain):

```bash
# old URL: check db/replace/address.json (production/development key) if present
docker compose exec -w /app app vendor/bin/wp search-replace \
  'https://old-domain.tld' 'http://localhost:8080' --all-tables --allow-root
docker compose exec -w /app app vendor/bin/wp cache flush --allow-root
```

`WP_HOME`/`WP_SITEURL` come from `.env` constants and override DB options, so the site boots on localhost even before search-replace — the replace fixes URLs inside post content, ACF fields, etc.

### Re-import into a RUNNING stack (no down -v needed)

The initdb mount only fires on first boot of an empty volume. When a fresh dump arrives mid-work, import live — no containers, volumes, or images are removed (verified).

**Preferred: `bin/db-import.sh`** (from `templates/db-import.sh` — always add it to the project). It auto-detects the dump (`db/db.sql` → `.sql.gz` → `.sql.zip`), recreates the DB, imports, pulls old URLs from `db/replace/address.json` (`production`, `development`, `other[]`; `%…%` runner placeholders skipped) and search-replaces them to `WP_HOME`, then flushes cache:

```bash
bin/db-import.sh                      # auto dump + URLs from address.json
bin/db-import.sh db/other.sql.gz      # explicit dump
bin/db-import.sh '' https://prod.tld  # explicit old URL
```

Manual equivalent:

```bash
docker compose exec db mariadb -uroot -proot -e "DROP DATABASE IF EXISTS ${DB_NAME}; CREATE DATABASE ${DB_NAME}"

docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" < db/db.sql          # .sql
gunzip -c db/db.sql.gz | docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME"   # .sql.gz
unzip -p db/db.sql.zip | docker compose exec -T db mariadb -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME"   # .sql.zip

docker compose exec -w /app app vendor/bin/wp cache flush --allow-root
# + wp search-replace if the dump comes from another domain (see above)
```

Drop/create as root (the app user may lack DROP rights); `-T` is required when piping into `exec`. The drop step is optional when the dump was made with default `--add-drop-table`, but it guarantees leftover tables from the old state don't survive.

Operational notes:

- **Cold re-import via initdb** (alternative): `docker compose down -v && docker compose up -d` — only the DB volume is recreated; images and project files are untouched.
- **Export back to the repo:** the app image has no mysqldump, so dump from the db container:
  `docker compose exec db mariadb-dump -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" > db/db.sql`
- The dump must target the compose-created database (`DB_NAME`). Plain `wp db export` / `mariadb-dump <db>` output is fine; dumps made with `--databases` embed `CREATE DATABASE`/`USE <other-name>` — align `DB_NAME` or strip those lines.
- Existing project also means an existing `composer.lock` — match the app image PHP version to it (see step 1), run `composer install` (not `update`), and reuse the project's real `.env` values (`DB_NAME`, salts) so hashed cookies/passwords keep working.

## Running multiple projects simultaneously

Each project directory is an isolated compose project (name = directory name): own containers, network, and DB volume — nothing shared. The only collision surface is host-published ports. Per project, set unique values in `.env`:

```dotenv
APP_PORT=8081     # second project; WP_HOME derives from it automatically
VITE_PORT=5174
```

`docker compose ls` lists running stacks; `docker compose down` in one project never touches the others. If two projects share a directory name (e.g. both called `web`), set `COMPOSE_PROJECT_NAME=<unique>` in that project's `.env`. Optional service ports (adminer `8081`, mailpit `8025`) collide the same way — offset them too.

## Common mistakes

| Symptom | Cause / fix |
|---|---|
| "Requirements Not Met — missing MySQL extension" | Image without `mysqli` (e.g. serversideup/php). Use `webdevops/php-nginx` |
| `composer require` fails on `symfony/* requires php >= X` | Lock resolved on a newer PHP than the app image (e.g. legacy `composer:2` bootstrap) — set `PHP_VERSION` in `.env` to the lock's PHP, or re-resolve with the app image |
| Assets 404 in dev / HMR dead | Missing `server` block in vite.config.js, `node` service not running, or port 5173 not published |
| Assets load from `/app/themes/sage/...` | Default `base` in vite.config.js not renamed to the real theme dir |
| `vendor/bin/wp: no such file` | Composer install failed earlier (check its output) — vendor was reverted |
| wp-cli "Error establishing a database connection" | `DB_HOST` must be the compose service name (`db`), not localhost |
| `Bind for 0.0.0.0:8080 failed: port is already allocated` | Another stack owns the port — change `APP_PORT` in `.env` (remember `WP_HOME`) |
| Dump present but site empty after `up` | Volume wasn't empty when initdb ran — `docker compose down -v && docker compose up -d` |
| Vite build: `UNLOADABLE_DEPENDENCY … vendor/livewire/…/livewire.esm.js` | Incomplete vendor package (composer killed mid-extract) — `rm -rf vendor/<pkg> && composer install` |
| Port "already allocated" but `lsof` shows no listener | Stale docker-proxy allocation after a daemon crash — bump the port in `.env` or restart Docker Desktop |
| `composer`/`pnpm` in containers hang for minutes | Docker Desktop daemon is wedged, not the network — check `docker info`, restart Docker Desktop |
| `ERR_NAME_NOT_RESOLVED` on the domain | Missing `/etc/hosts` entry (up.sh's sudo step was skipped), or a `.local` TLD — macOS sends `*.local` to mDNS; use `.test` |
| `.test` domain spins ~30s, then name-not-resolved | Dead resolver behind `/etc/resolver/test` (Herd/Valet installed but stopped) — add the `/etc/hosts` entry (takes precedence) or start Herd |
| Domain resolves but traefik returns 504 | App is on a different network than the traefik answering :80 (stale `PROXY_NETWORK` — rerun `bin/up.sh`, it re-detects from the :80 publisher), or missing `traefik.docker.network=${PROXY_NETWORK}` label |
| Domain returns 404 from traefik | App container not on the proxy network, or `APP_HOST`/`APP_SLUG` empty in `.env` (router rule = `Host(\`localhost\`)`) |
| `WP_HOME` ends up as `http://` (redirects to `http://localhost/`) | `.env` used `${APP_HOST}` interpolation with `APP_HOST` defined lower in the file — write the literal URL |
| Permalinks 404 on subpages | nginx default `try_files` handles `/index.php` fine; flush permalinks: `wp rewrite structure '/%postname%/' --hard` |
| Multisite subdirectory | Needs extra nginx rewrites — webdevops supports vhost override via mounted conf; treat as advanced, not covered here |

## Cleanup

`docker compose down -v` removes containers + DB volume (project files stay).
