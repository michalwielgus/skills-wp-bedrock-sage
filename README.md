# skills-wp-bedrock-sage

Claude Code skills for building WordPress projects the way I do: **Bedrock + Sage 11**
spawned on public Docker images, **ACF Composer** blocks, **Livewire 4 + TypeScript**,
design systems in `theme.json`, and Pest testing. Battle-tested conventions extracted
from real Develtio projects.

## Install

```bash
npx skills@latest add michalwielgus/skills-wp-bedrock-sage
```

The [skills CLI](https://skills.sh) asks interactively which skills to
install, for which agents (Claude Code, Cursor, Codex, …), and whether to
install into the current project or globally (`-g`). Non-interactive:

```bash
npx skills@latest add michalwielgus/skills-wp-bedrock-sage -s '*' -a claude-code -y      # project
npx skills@latest add michalwielgus/skills-wp-bedrock-sage -s '*' -a claude-code -y -g   # global
```

Re-run anytime to update. The skills reference each other as sibling
directories, so install the "pairs with" skills together.

## What's inside

| Skill | What it does | Pairs with |
|---|---|---|
| **wp-bedrock-docker** | Spawns a complete Bedrock + Sage 11 project on public Docker images only (`webdevops/php-nginx`, `mariadb`, `node` — no custom builds). Local domains `{branch}.{repo}.test` via Traefik that follow the git branch, DB auto-import from `db/db.sql[.gz\|.zip]`, optional redis/rabbitmq/phpmyadmin/mailpit via compose profiles, one-command boot (`bin/up.sh`), wp-cli via composer. | boilerplate, guidelines |
| **wp-sage-boilerplate** | Theme scaffolding: base abstractions (`BaseBlock`, static repositories → spatie/laravel-data DTOs, casts, enums as the single source of slugs), Livewire 4 wiring for WordPress/Acorn, strict TypeScript frontend baseline (`app.ts`, `livewire` vite alias, ambient types). | guidelines |
| **wp-sage-blocks** | ACF Composer blocks: the full block contract (class ↔ kebab-case view ↔ `acf/name`), InnerBlocks parent/child, Blade view conventions with `@class([...])` grouped per WordPress CSS coding standards, reusable field partials, editor previews. | boilerplate, guidelines |
| **wp-sage-guidelines** | PHP and Blade/Tailwind style guides (layers & responsibilities, DTO/cast/enum patterns, class-grouping rules) plus the project `CLAUDE.md` template. Snapshotted into each spawned project's `CLAUDE.md` + `.claude/guidelines/`, so conventions travel with the repo. | — |
| **wp-sage-testing** | Pest + Brain Monkey + Orchestra Testbench layering for Sage themes: pure units (enums, helpers), WP-function stubs, laravel-data DTO/cast tests — with the WP-classes stub bootstrap included. | — |
| **wp-theme-design-system** | Generates a design system from Figma / a brief / token lists: `theme.json` (slugs only), all values as CSS custom properties in Tailwind 4 `@theme static`, hand-maintained responsive `--wp--preset--*` (desktop/mobile spacing & font presets that core theme.json can't express), `.text-style-*` role classes. | — |

## Project scripts (installed into every spawned project)

| Script | Purpose |
|---|---|
| `bin/up.sh` | One-command boot: `.env` + salts + `APP_KEY`, branch-following `.test` domain + `/etc/hosts`, Traefik network auto-detection, containers, composer installs (root + theme), DB import when empty, URL report with wp-admin credentials. Flags: `--app-port`, `--vite-port`, `--host`, `--tld`; `BUILD=1` for a production asset build. |
| `bin/db-import.sh` | Import `db/db.sql[.gz\|.zip]` into the running stack, `wp search-replace` old URLs (from args or `db/replace/address.json`), reset a known local admin. |
| `bin/hosts.sh` | Add the project domain to `/etc/hosts` (interactive sudo). |
| `bin/wp` | Wrapper mounted into the app container as global `wp` (needed by the theme's `post-autoload-dump` → `wp acorn package:discover`). |

## Requirements

- Docker Desktop (that's it for spawning — PHP/composer run in containers)
- Node ≥ 18 on the host for the Vite dev server (`pnpm dev`)
- pnpm (the default; an existing theme with a `yarn.lock` or `package-lock.json` keeps its manager)

## Usage

Start a new session in Claude Code and ask:

```
Spin up a new Bedrock + Sage project in Docker, with redis and phpmyadmin
```

or point it at an existing Bedrock repo with a `db/db.sql.gz` dump — the skills
handle both. Skills trigger automatically from their descriptions; you can also
invoke them explicitly (`/wp-bedrock-docker`, `/wp-sage-blocks`, …).

## License

MIT
