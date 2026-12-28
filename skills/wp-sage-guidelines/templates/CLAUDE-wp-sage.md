# CLAUDE.md — WordPress / Sage 11 project template

<!--
  Copy this file to the project root (or theme root) as CLAUDE.md and fill in
  the <placeholders>. Delete sections that don't apply to the project.
-->

## Project

- **Stack:** WordPress (Bedrock) + Sage 11 / Acorn 6, ACF Pro + ACF Composer, spatie/laravel-data, **Livewire 4**, Alpine.js, Tailwind CSS 4 (CSS-first config), **TypeScript** (strict — never plain JS), Vite.
- **Theme path:** `web/app/themes/<theme-name>`
- **Text domain:** `<theme-name>`
- **Local URL:** `<https://project.test>` — always verify changes here in the browser.
- **Multisite:** <yes/no — if yes, list locales and blog IDs>

## Commands

Run from the theme directory (use the theme's own manager if it has a `yarn.lock` or `package-lock.json`):

```bash
pnpm dev             # Vite dev server (HMR)
pnpm build           # production build (also regenerates theme.json)
pnpm lint            # eslint (typescript-eslint) + stylelint + pint
pnpm lint:types      # tsc --noEmit
composer test        # Pest (if tests are set up)
wp acorn acf:cache   # rebuild ACF Composer cache (blocks/fields not updating)
wp acorn optimize:clear
pnpm translate       # regenerate .pot and update .po files
```

## Conventions

Follow the global skills and guidelines — they define this project's architecture:

- **Local environment / spawning** (Docker: nginx+FPM, MariaDB, Vite HMR — public images only): `wp-bedrock-docker` skill.
- **Blocks** (creating/editing Gutenberg blocks, InnerBlocks, ACF fields): `wp-sage-blocks` skill.
- **Design system** (theme.json, tokens: colors/typography/spacing, responsive presets from Figma or a brief): `wp-theme-design-system` skill.
- **Base structure** (abstract classes, repositories, DTOs, enums, scaffolding): `wp-sage-boilerplate` skill.
- **Tests**: `wp-sage-testing` skill.
- **PHP style** (layers, repositories, DTOs, casts, enums): `.claude/guidelines/wp-sage-php.md`.
- **Blade/Tailwind style** (`@class([...])` grouping per WP CSS standards, components, Alpine): `.claude/guidelines/wp-sage-blade.md`.

The guidelines in `.claude/guidelines/` are project-local snapshots (copied by `bin/up.sh` from the global set) — they travel with the repo, so conventions work for every contributor and agent.

Non-negotiables:

- No `WP_Query`/`get_field()` outside repositories, casts, and block `with()` (via the `AcfFields` trait).
- Views consume DTOs only; all strings translated with `__('…', '<theme-name>')`.
- Class lists in Blade: `@class([...])`, one group per line, WP CSS standards order (display → positioning → box model → colors & typography → other), conditionals last.
- Post type / taxonomy / variant identifiers exist only as enum cases (`App\Enums`).
- Frontend code is TypeScript (`resources/js/**/*.ts`, strict, no `any`); Livewire 4 bundled manually via the `livewire` vite alias + `@livewireScriptConfig` (never `@livewireScripts`).
- Commits: gitmoji + imperative English subject (`✨ Add hero block`, `🐛 Fix menu height on Safari`).

## Verification

- After frontend/block changes: check the block in the Gutenberg editor (preview mode) **and** on the frontend at the local URL.
- After adding a block/field group: `wp acorn acf:cache` if fields don't show up.
- Before finishing: `pnpm lint` (+ `composer test` when tests exist).

## Project-specific notes

<!-- Custom post types, integrations (CF7, SMTP, search), deployment quirks, etc. -->
- <note>
