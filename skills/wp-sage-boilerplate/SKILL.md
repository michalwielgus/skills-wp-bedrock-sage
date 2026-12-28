---
name: wp-sage-boilerplate
description: Use when starting a new WordPress theme on Sage 11 / Acorn, scaffolding theme structure, or adding base abstractions (base block class, repositories, DTOs, enums, options pages) to an existing Sage theme.
---

# WP Sage 11 Theme Boilerplate

## Overview

Scaffolds a Sage 11 (Acorn 6) theme the way Michał builds them: ACF Composer blocks on a shared abstract base, static repositories returning spatie/laravel-data DTOs, backed enums as the single source of truth for post types / taxonomies / UI variants, Tailwind 4 (CSS-first config), **TypeScript** (never plain JS), Alpine.js + **Livewire 4**.

Runs inside a Bedrock structure (`web/app/themes/<theme>`). Theme text domain = theme directory name (referred to as `'main'` below — replace with the actual text domain).

## Required packages

Fresh Sage 11 (verified 2026-07) ships PHP ≥8.3, **Acorn 6** on illuminate 13, Tailwind 4, Vite 8 — keep what `create-project` resolves and add on top:

```bash
composer require livewire/livewire:^4.0 log1x/acf-composer log1x/navi log1x/pagi \
  log1x/poet log1x/sage-directives log1x/sage-svg spatie/laravel-data
composer require --dev laravel/pint
# if redis caching is needed — match the illuminate major Acorn ships (currently 13):
composer require illuminate/redis:^13.0 predis/predis:^3.0

# pnpm by default; a theme that already has a yarn.lock or package-lock.json keeps its manager.
# In a wp-bedrock-docker project prefix with `docker compose run --rm node`, or run `pnpm install` on the host first.
pnpm add alpinejs @alpinejs/collapse @alpinejs/focus async-alpine swiper
pnpm add -D typescript typescript-eslint eslint @wordpress/dom-ready \
  prettier stylelint stylelint-config-standard-scss stylelint-config-tailwindcss
```

Version rules (checked 2026-07): Livewire 4 requires Laravel ^10–^13 → pairs with Acorn 6; `@wordpress/dom-ready` is a devDependency purely for TS types (the Roots vite plugin externalizes `@wordpress/*` to `window.wp` at build). Log1x packages have no new majors (acf-composer 3.x, navi 3.x, poet 2.x, pagi 1.x, sage-directives 2.x, sage-svg 2.x).

## Directory layout (`app/`)

| Directory | Purpose |
|---|---|
| `Blocks/` | ACF Composer blocks; `Abstract/BaseBlock.php`, `Traits/AcfFields.php` |
| `Repositories/` | Static repositories; `Abstracts/WpPostRepository.php` |
| `Data/` | spatie/laravel-data DTOs; `Cast/` for custom casts |
| `Enums/` | Backed string enums: `PostType`, `Taxonomy`, UI variants (`ButtonStyle`…) |
| `Fields/` | ACF field groups for post types; `Partials/` for reusable field groups |
| `Options/` | ACF Composer options pages |
| `View/Composers/` | Acorn view composers (one per section/partial) |
| `Common/` | Procedural WP setup (`ThemeSupport`, `Menu`, `Gutenberg`, `RESTApi`), `require`d from `setup.php` |
| `Services/` + `Providers/` | Service classes registered via Acorn service providers |
| `Livewire/` | Livewire 4 components (filterable lists, search, pagination) |
| `Directives/` | Custom Blade directives (extends `Log1x\SageDirectives\Directives\Directives`) |
| `Helpers/` | Static helper classes (`ThemeHelper`, `TranslationHelper`) |

## Base abstractions

Copy from `templates/` in this skill directory (adjust namespace, category, text domain):

- `templates/BaseBlock.php` — abstract block base: shared category/icon/mode, `getClasses()` (adds `has-background-image`), `getStyle()` (maps Gutenberg style settings + `backgroundColor`/`textColor` presets to inline CSS custom properties), theme-gradient helpers for ACF selects.
- `templates/AcfFields.php` — trait memoizing `get_fields()` on the block instance; always read fields via `$this->getField('name')`.
- `templates/WpPostRepository.php` — abstract static repository: `$postType` (enum), `$dataObject` (DTO class), `getPost()`, `getPosts()`, `getPaginatedPosts()`, `getByTerms()`.
- `templates/PaginatedQuery.php` — DTO wrapping `WP_Query` + item collection with pagination accessors.
- `templates/PostData.php` — reference DTO: `WP_Post` behind `WpPostCast`, lazy memoized accessors calling WP template functions.
- `templates/WpPostCast.php`, `templates/NullableEnumCast.php` — spatie/laravel-data casts.
- `templates/AcfLinkData.php`, `templates/AcfLinkCast.php` — DTO + cast for ACF link fields (used by every block/component with a link).

A concrete repository only sets the statics and adds query methods:

```php
class ProductRepository extends WpPostRepository
{
    public static PostType $postType = PostType::Product;

    public static string $dataObject = ProductData::class;
}
```

## Enums drive configuration

`config/poet.php` registers CPTs/taxonomies keyed by enum values — never raw strings:

```php
'post' => [
    PostType::Product->value => [
        'labels' => ['singular' => __('Product', 'main'), 'plural' => __('Products', 'main')],
        'supports' => ['title', 'editor', 'thumbnail'],
        // ...
    ],
],
```

UI-variant enums carry their own presentation logic:

```php
enum ButtonStyle: string
{
    case Primary = 'primary';

    public function label(): string { /* match with __('…', 'main') */ }

    public function class(): string { return 'tw-button--' . $this->value; }
}
```

`label()` feeds ACF select choices (`Arr::mapWithKeys(ButtonStyle::cases(), fn ($c) => [$c->value => $c->label()])`), `class()` feeds Blade views.

## Block editor control

`config/blocks.php` holds `allowedBlocks` (core allowlist), `allowedPostBlocks` (per-post-type allowlist), `blockStyles`, `customCategories`. A `BlocksService` (registered via `BlocksServiceProvider`) hooks `allowed_block_types_all`, `block_categories_all`, `render_block`. ACF blocks pass automatically; only `core/*` are filtered against the allowlist.

Disable the ACF innerblocks wrapper once in `app/filters.php`:

```php
add_filter('acf/blocks/wrap_frontend_innerblocks', fn ($wrap, $name) => false, 10, 2);
```

## Frontend

**CSS — Tailwind 4, CSS-first** (`resources/css/app.css`): no `tailwind.config.js`; use `@import "tailwindcss"`, `@source` for Blade/PHP paths, `@source inline(...)` to safelist classes built dynamically in PHP. Split into `pallette.css`, `variables.css`, `base.css`, `utilities.css`, `blocks/*.css`, `pages/*.css`, `editor/*.css`. Component classes follow BEM with `tw-` prefix (`tw-button--primary`) — stylelint enforces the pattern.

**TypeScript — always, never plain JS** (verified on Livewire 4 + Vite 8, `tsc --noEmit` + interactive E2E):

- Entries are `resources/js/app.ts` and `resources/js/editor.ts`; reference `resources/js/app.ts` in the layout's `@vite([...])` and in `vite.config` `input`.
- Copy `templates/tsconfig.json` (strict, `moduleResolution: bundler`, `paths` for the `livewire` alias) and both declaration files `templates/livewire.d.ts` + `templates/modules.d.ts` → `resources/js/types/` (`modules.d.ts` covers `@alpinejs/collapse`, `@alpinejs/focus`, `async-alpine` — none ship types; keep such ambient `.d.ts` files free of top-level imports or the `declare module` blocks silently stop being ambient).
- Alpine + Livewire come from the vendor ESM bundle through a `livewire` alias — add to `vite.config` resolve.alias: `livewire: '/vendor/livewire/livewire/dist/livewire.esm.js'` (tsconfig `paths` mirrors it for types).
- `templates/app.ts` is the reference entry: Alpine plugins (`collapse`, `focus`, `async-alpine`), lazy modules via `Alpine.asyncAlias((name) => import('./alpineModules/${name}.ts'))`, then `Livewire.start()`. Behaviour lives in `alpineModules/` / `alpineExtensions/` as `.ts`, never inline `<script>`.
- Follow the global TS standards: strict mode, no `any`, explicit return types, named exports.

## Livewire 4 wiring (WordPress/Acorn)

Verified end-to-end (component render + `wire:click` round-trip over the hashed `/livewire-<hash>/update` route):

1. `functions.php`: add routing to the Acorn bootstrap —
   `Application::configure()->withProviders([...])->withRouting(wordpress: true)->boot();`
2. `layouts/app.blade.php`: `@livewireStyles` in `<head>`; **`@livewireScriptConfig`** before `wp_footer()` (NOT `@livewireScripts` — the theme bundles Livewire itself via the ESM import in `app.ts`; both at once double-boots Alpine).
3. `APP_KEY` must exist in the Bedrock `.env` (see **wp-bedrock-docker**).
3a. Theme `composer.json` — package discovery after every autoload dump:
   ```json
   "scripts": {
     "post-autoload-dump": [
       "Roots\\Acorn\\ComposerScripts::postAutoloadDump",
       "wp acorn package:discover --ansi --allow-root"
     ]
   }
   ```
   (`wp` must be in PATH — in the Docker stack it's the mounted `bin/wp` wrapper, see **wp-bedrock-docker**.)
4. Components: classes in `app/Livewire/` + views in `resources/views/livewire/` (v3-style class components — fully supported in v4), embed with `<livewire:component-name />`. Lists follow the repository pattern (`WithPagination`, `#[Url]`, repositories → DTOs).

**Routes** (`routes/web.php`): Acorn router for non-WP endpoints (e.g. `site.webmanifest` built from `Vite::asset()`).

## Tooling

- `pint.json`: `"preset": "laravel"` + `ordered_imports`, `concat_space: one`, `blank_line_between_import_groups`.
- `.prettierrc`: `{ "singleQuote": true }`.
- stylelint: standard-scss + tailwindcss configs, BEM `selector-class-pattern`.
- `package.json` scripts: `dev`, `build`, `lint` (ts+css+php), `lint:types` (`tsc --noEmit`), `translate:*` (wp i18n make-pot/update-po/make-mo/make-json). eslint via `typescript-eslint` flat config.

## New theme checklist

1. Install composer/pnpm packages; verify `vite.config.js` uses `@roots/vite-plugin` + `@tailwindcss/vite`; fix the hardcoded `base` theme dir.
2. Convert entries to TypeScript: `app.ts`/`editor.ts`, `templates/tsconfig.json`, `templates/livewire.d.ts`, `livewire` alias in vite config, update `@vite([...])` in the layout.
3. Wire Livewire 4: `withRouting(wordpress: true)`, `@livewireStyles` + `@livewireScriptConfig`, `APP_KEY`.
4. Copy base abstractions from `templates/`, set namespace + block category + text domain.
5. Create `PostType`/`Taxonomy` enums, wire `config/poet.php`.
6. Create `config/blocks.php` + `BlocksService`/`BlocksServiceProvider`.
7. Split `resources/css/` and set `@source` paths in `app.css`.
8. Set up `pint.json`, `.prettierrc`, stylelint, `lint:types`, lint-staged + husky.
9. All user-facing strings through `__('…', '<textdomain>')`.

## Related skills and guidelines

- Creating blocks: **wp-sage-blocks** skill.
- Tests: **wp-sage-testing** skill.
- Code style details: `../wp-sage-guidelines/references/wp-sage-php.md`, `../wp-sage-guidelines/references/wp-sage-blade.md` (sibling **wp-sage-guidelines** skill; if not installed, follow the summary rules in this file).
