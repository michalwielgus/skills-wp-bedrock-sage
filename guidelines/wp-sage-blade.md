# Blade & Tailwind Guidelines (WP / Sage 11)

How Blade views are written in Michał's Sage themes. Applies to `resources/views/**` (blocks, sections, partials, components, livewire).

## Class attribute formatting

All non-trivial class lists go through Laravel's class-array helpers:

- Plain elements: `@class([...])`
- Component roots receiving `$attributes`: `$attributes->class(Arr::toCssClasses([...]))`
- Passing classes into components: `:class="Arr::toCssClasses([...])"`

A bare `class="..."` string is fine only for 1–3 classes with no conditions.

### Grouping rule

**One array entry per line. Each entry is one group of related utilities. Groups ordered per the [WordPress CSS coding standards](https://developer.wordpress.org/coding-standards/wordpress-coding-standards/css/) property order:**

1. **Display** — `hidden`, `flex`, `grid`, `flex-col`, `items-*`, `justify-*`, `gap-*`, `grid-cols-*`
2. **Positioning** — `relative`, `absolute`, `inset-*`, `top-*`, `z-*`, `overflow-*`
3. **Box model** — `w-*`, `h-*`, `min-h-*`, `max-w-*`, `p-*`, `m-*`, `border`, `rounded-*`
4. **Colors & typography** — `bg-*`, `text-*`, `font-*`, `leading-*`, `tracking-*`, `underline`
5. **Other** — `transition-*`, `duration-*`, `cursor-*`, `opacity-*`, `shadow-*`, animations

Then, after the static groups:

6. **Injected/computed classes** — `$block->classes`, enum-driven variants
7. **Conditional entries** (`'…' => $condition`) — last, one condition per line

```blade
<div
  id="{{ $block->block->anchor ?? $block->block->id }}"
  @class([
    'flex flex-col gap-4.5',
    'relative overflow-hidden',
    'min-h-80 px-8 py-10',
    'bg-base-white text-gray-500',
    'transition-transform duration-300',
    $block->classes,
    'col-span-1 lg:col-span-2' => $size === 'normal',
    'col-span-1' => $size === 'small',
  ])
  @style($style)
>
```

Within a group, responsive and state variants stay next to their base utility (`flex-col lg:flex-row`, `opacity-100 hover:opacity-80`). Overrides with `!` prefix stay in their natural group.

## Components

- Reusable UI = anonymous Blade components in `resources/views/components/` (`<x-button>`, `<x-heading>`, `<x-constrained>`, `<x-video>`). Class-based components (`app/View/Components/`) only when they need logic/DI.
- Declare an explicit `@props([...])` contract with defaults at the top of every component.
- Variant/size/icon choices are backed enums; the component maps them via `Enum::cases()` → `$case->class()` (BEM classes like `tw-button--primary`), with a safe fallback:

```blade
@props([
    'style' => 'primary',
    'size' => 'default',
])

@php
    $styles = Arr::mapWithKeys(\App\Enums\ButtonStyle::cases(), fn ($case) => [$case->value => $case->class()]);
@endphp

<button
    {{
        $attributes->class(Arr::toCssClasses([
            'tw-button',
            Arr::get($styles, $style, 'tw-button--primary'),
        ]))
    }}
>
```

- Shorthand bindings where possible: `<x-accordeon :$title>`, `:only-icon="true"`.
- Dynamic icon components: `<x-dynamic-component :component="'icon.' . $icon" />`.

## Data into views

- Views receive ready data: DTOs (spatie/laravel-data), collections of DTOs, scalars. No `WP_Query`, `get_field()`, or business logic in templates.
- Blocks: data prepared in the block's `with()`. Sections/partials: view composers (`app/View/Composers/`). Lists: Livewire components.
- Small presentation-only transforms allowed via `@php` blocks or helpers (`ThemeHelper::…`), kept to a few lines.
- Iterate with `@each('partials.team.member', $members, 'member')` for partial-per-item, `@foreach` otherwise. Guard with `$collection->isEmpty()` / `@if` before rendering wrappers.

## Escaping & i18n

- `{{ }}` by default; `{!! !!}` only for trusted WP-rendered content (post titles with entities, WYSIWYG fields, term names).
- Every hardcoded string through `__('…', '<textdomain>')` / `@lang`.

## Interactivity (Alpine + Livewire)

- State on the element: `x-data="{ expanded: false }"`, toggles via `x-on:click`, transitions via `x-collapse`/`x-show` + `x-cloak`.
- Class toggling from Alpine state via `x-bind:class="{ '…': expanded }"`.
- Anything bigger than a toggle → lazy TypeScript module in `resources/js/alpineModules/<name>.ts` (async-alpine). Never inline `<script>` in views.
- Accessibility is part of the pattern: `sr-only` labels, `aria-hidden` bound to state, `aria-expanded` on toggles, custom directives `@sr` / `@spellphone` for screen-reader text.

## Styling boundaries

- Tailwind utilities in views; component classes (`tw-*`, BEM: `block__element--modifier`) defined in `resources/css/` when a pattern repeats or needs pseudo-elements.
- No inline `style=""` except values genuinely computed at runtime (ACF background image URL/opacity) — and prefer `@style([...])` / CSS custom properties (`--bg-image`) consumed by a class.
- Block-level CSS files: `resources/css/blocks/<name>.css`, scoped under `.wp-block-<name>`, `@apply` allowed for WYSIWYG content styling.
