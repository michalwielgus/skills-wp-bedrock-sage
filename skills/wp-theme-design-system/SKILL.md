---
name: wp-theme-design-system
description: Use when creating or updating a design system in a Sage/WP theme — theme.json, design tokens (colors, typography scale, spacing scale, radii, shadows), responsive desktop/mobile presets — from a Figma file, a written brief, or explicit lists of colors/sizes/spacings.
---

# WP Theme Design System (theme.json + CSS tokens)

## Overview

Turns design input (Figma / brief / token lists) into the Develtio design-system architecture used in `starter-project` and `febumed`: **theme.json exposes only slugs to the editor; every value lives in CSS custom properties**, and WordPress global styles are disabled so the theme fully owns `--wp--preset--*` — including responsive overrides that core theme.json cannot express.

Files produced (theme paths; use the project's existing `resources/styles/` or `resources/css/`):

| File | Role |
|---|---|
| `theme.json` | Editor contract: palette/fontSizes/spacingSizes slugs, layout sizes, `styles.elements` + per-block `styles.blocks` |
| `resources/styles/theme.css` | Tailwind 4 `@theme static` — ALL token values: colors, `--text-<role>-{mobile,laptop,desktop}`, spacing tokens, radii, shadows, header heights, z-index layers |
| `resources/styles/wp-presets.css` | Hand-maintained `--wp--preset--*` vars with `@media` overrides (responsive spacing + font presets) |
| `resources/styles/presets.css` | `.text-style-<role>` classes composing responsive text utilities |
| `app/Services/AssetService.php` | Must remove core global styles (see below) — otherwise WP prints static presets that fight ours |

Copy skeletons from `templates/` (`theme.json`, `theme.css`, `wp-presets.css`, `presets.css`) and fill them with the gathered tokens.

## Step 1 — gather tokens

Priority of sources:

1. **Figma** (link provided): use the Figma MCP tools — `get_variable_defs` for variables (colors, spacing, radii, type scale), `get_design_context`/`get_screenshot` for pages to infer roles. Collect: color styles with names, text styles (size/line-height/weight per breakpoint frame — desktop AND mobile frames), auto-layout gaps and section paddings (these are the spacing scale), corner radii, effects (shadows).
2. **Explicit lists** in the request (colors, sizes, spacings) — take verbatim.
3. **Brief/description** — derive sensible defaults and SAY which values were assumed.

Always establish (ask if truly unknowable): breakpoints (default: mobile-first, `64rem` laptop, optional `120rem`/3xl desktop), content width (`contentSize`), font families + where they're hosted (local `resources/fonts/` preferred), and whether the palette needs full 50–950 primitives or a flat semantic set.

## Step 2 — normalize

- **Units:** everything in `rem` (px ÷ 16). Keep the px value in a comment: `--text-page-title-desktop: 2.25rem; /* 36px */`.
- **Colors:** semantic names, not visual ones (`--color-primary`, `--color-ink`, `--color-muted` — not `--color-pink`). Flat set: RGB triplets when alpha variants are needed (`--color-primary: rgb(209 56 109); /* #D1386D */`). Full primitives (50–950 per hue) only when the Figma actually defines them — then add the semantic layer on top (text/background/border/surface/cta roles referencing primitives), mirroring `colors.config.js` from starter-project.
- **Type roles**, not tag names: `hero-title`, `mega-title`, `page-title`, `page-subtitle`, `element-title`, `normal`, `small` (or `heading-1..6`, `lead`, `medium`… — follow what the Figma names). Each role gets mobile + desktop (+ laptop when the design distinguishes it).
- **Spacing scale:** WP slugs are numeric `20–80` (steps of 10, extend if needed). Values per breakpoint from section paddings/gaps in the design — mobile values ~50–70% of desktop is typical.

## Step 3 — generate

### theme.json (see `templates/theme.json`)

- `settings.color.palette`: `{ "slug": "primary", "color": "var(--color-primary)", "name": "Primary" }` — **always `var(...)`, never a hex literal** (single source of truth stays in CSS). Disable everything custom: `custom: false`, `defaultPalette: false`, `customGradient: false`…
- `settings.spacing.spacingSizes`: numeric slugs with the **mobile** value (`defaultSpacingSizes: false`); responsive behavior comes from wp-presets.css.
- `settings.typography.fontSizes`: either fluid (`"fluid": { "min": "<mobile>", "max": "<desktop>" }`, `fluid: true` globally — starter generation) or `var(--font-sizes-wp-<role>-desktop)` (febumed generation). **Default to fluid** for new projects; use the var flavor when the design has hard mobile/laptop/desktop steps instead of smooth scaling.
- `styles.elements.heading` (family/weight/line-height/letter-spacing) + `h1..h6` → preset font sizes; `styles.typography` for body defaults.
- `styles.blocks["acf/<block>"]`: per-block background/text colors and nested `core/paragraph` typography — this is how section themes (white/soft alternation) are declared.
- `settings.layout`: `contentSize`/`wideSize` in rem.

This file is the SOURCE; the Roots vite plugin (`wordpressThemeJson`) merges Tailwind tokens and emits `public/build/assets/theme.json` (wired via the `theme_file_path` filter — see **wp-sage-boilerplate**). Rebuild assets after edits.

### theme.css — `@theme static` (see `templates/theme.css`)

All values live here, grouped: colors → typography scale (`--text-<role>-{mobile,laptop,desktop}` + `--font-display`/`--font-body`) → spacing tokens (`--spacing-section-y-{mobile,laptop,desktop}`, `--spacing-inner-*`) → radii → shadows → chrome (header heights incl. admin-bar composites, z-index layers). `@theme static` (not bare `@theme`) so Tailwind emits every var even when unused in content — theme.json and wp-presets depend on them at runtime.

### wp-presets.css (see `templates/wp-presets.css`)

`:root` block that hand-maintains what global styles would have printed: every `--wp--preset--spacing--*` and `--wp--preset--font-size--*` (+ `--wp--preset--color--*` when palette colors are referenced by blocks), **with `@media (width >= …)` overrides flipping mobile → laptop → desktop values**. This is the trick that makes editor spacing/size pickers responsive — core theme.json can't do this. Fluid fonts mirror theme.json as `clamp(min, <vw>, max)`.

### presets.css

One `.text-style-<role>` class per type role: `@apply text-<role>-mobile lg:text-<role>-laptop 3xl:text-<role>-desktop;` (drop the laptop step when the role has only two sizes). Blade views use these classes; raw `text-*` utilities from the scale are for one-offs.

### AssetService

```php
remove_action('wp_enqueue_scripts', 'wp_enqueue_global_styles');
remove_action('wp_footer', 'wp_enqueue_global_styles', 1);
```

Without this, WP prints its own static `--wp--preset--*` values and the responsive overrides lose specificity games.

## Step 4 — verify

1. `pnpm build` (or the theme's own manager if it has a `yarn.lock` or `package-lock.json`) — vite must emit `public/build/assets/theme.json` without errors; inspect it: palette slugs present, fontSizes carry fluid/var values.
2. Frontend: section paddings change across the breakpoints (resize or Playwright at 375px vs 1440px); headings shrink on mobile.
3. Editor: spacing picker shows the 20–80 scale, font-size picker the named roles, palette only the project colors (no WP defaults).
4. `grep -R "wp_enqueue_global_styles" app/` — removals in place.
5. No hex literal exists in both theme.json and theme.css for the same color (single source only).

## Common mistakes

| Mistake | Fix |
|---|---|
| Hex values duplicated in theme.json palette | Palette entries must be `var(--color-*)`; hex lives once in theme.css |
| Spacing presets identical on all viewports | Overrides belong in wp-presets.css `@media` blocks — theme.json spacingSizes are static by design |
| Editor shows WP default colors/sizes | Missing `defaultPalette/defaultFontSizes/defaultSpacingSizes: false` + `custom*: false` |
| Presets work on front, not in editor | Editor stylesheet must include wp-presets.css (add to `editor.css` imports) |
| Tokens purge away in production build | Use `@theme static`, not `@theme` |
| `--wp--preset--*` printed twice with different values | Core global styles not dequeued in AssetService |
| Type roles named after tags (`--text-h2`) | Name after roles (`page-title`, `element-title`) — tags map to roles in theme.json elements |
