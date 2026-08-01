---
name: wp-sage-blocks
description: Use when creating or editing Gutenberg blocks in a Sage 11 theme with ACF Composer — single blocks, parent blocks with InnerBlocks, child blocks, block Blade views, ACF field definitions, or reusable field partials.
---

# WP Sage ACF Composer Blocks

## Overview

Every block extends the theme's `App\Blocks\Abstract\BaseBlock` (see **wp-sage-boilerplate** skill) and follows one contract: PHP class defines metadata + fields + view data; the Blade view renders markup with Tailwind classes formatted per `../wp-sage-guidelines/references/wp-sage-blade.md` (sibling **wp-sage-guidelines** skill).

Naming: class `PascalCase` (`ProcessSteps`) → view `resources/views/blocks/kebab-case.blade.php` (`process-steps.blade.php`) → block name `acf/process-steps`. Field group slug: `block_snake_case`.

## Simple block

```php
<?php

declare(strict_types=1);

namespace App\Blocks;

use App\Blocks\Abstract\BaseBlock;
use App\Blocks\Traits\AcfFields;
use Log1x\AcfComposer\Builder;

class Accordeon extends BaseBlock
{
    use AcfFields;

    public $name = 'Accordeon';

    public $description = 'A simple Accordeon block.';

    public $supports = [
        'align' => false,
        'align_text' => false,
        'align_content' => false,
        'full_height' => false,
        'anchor' => false,
        'mode' => true,
        'multiple' => true,
        'jsx' => false,
    ];

    public function with()
    {
        return [
            'title' => $this->getField('title') ?: '',
            'content' => $this->getField('content') ?: '',
        ];
    }

    public function fields()
    {
        $builder = Builder::make('block_accordeon');

        $builder
            ->addTextarea('title', [
                'label' => __('Title', 'main'),
                'new_lines' => 'br',
                'rows' => 2,
            ])
            ->addWysiwyg('content', [
                'label' => __('Content', 'main'),
            ]);

        return $builder->build();
    }
}
```

Rules:

- **Always read ACF values through `$this->getField('name')`** (the `AcfFields` trait memoizes `get_fields()`); never call `get_field()` directly in a block.
- `with()` returns everything the view needs — the view must not query anything itself. Lists come from repositories (`TeamRepository::getPosts()`), returning DTOs.
- When the block uses Gutenberg supports (color/spacing), pass `'style' => $this->getStyle()` from `with()` and render it with `@style($style)`.
- Every label/user string through `__('…', '<textdomain>')`.
- ACF field structures cast to DTOs at the boundary: plain link fields → `AcfLinkData::from($this->getField('link') ?: [])`, button groups → `ButtonLinkData::from(...)`, enum values via `EnumCast`/`NullableEnumCast`. Use the theme's existing DTOs (`app/Data/`) before creating new ones.

## Parent block with InnerBlocks

Parent: `'jsx' => true` in `$supports`, pass `allowedBlocks` (and optionally `template`) from `with()`:

```php
public $supports = [
    // ...
    'jsx' => true,
    'spacing' => [
        'margin' => ['top', 'bottom'],
        'blockGap' => ['vertical'],
    ],
];

public $spacing = [
    'blockGap' => ['top' => '1rem'],
];

public function with()
{
    return [
        'style' => $this->getStyle(),
        'allowedBlocks' => ['acf/accordeon'],
        'template' => [
            ['core/heading', ['content' => 'Add a title']],
        ],
    ];
}
```

Parent view renders the slot:

```blade
<InnerBlocks
  template="{{ wp_json_encode($template) }}"
  allowedBlocks="{{ wp_json_encode($allowedBlocks) }}"
/>
```

Child block locks itself to the parent:

```php
public $parent = [
    'acf/accordeons',
];
```

`blockGap` from supports surfaces as CSS vars via `BaseBlock::getStyle()` — consume with `gap-y-(--block-gap-y)` / `gap-(--block-gap)` on the flex/grid wrapper.

The theme must disable ACF's extra InnerBlocks wrapper (`acf/blocks/wrap_frontend_innerblocks` → `false`, set once in `app/filters.php`).

## Block Blade view contract

```blade
<div
  id="{{ $block->block->anchor ?? $block->block->id }}"
  @class([
    $block->classes,
  ])
  @style($style)
>
  {{-- content --}}
</div>
```

- Root element always gets `id` (anchor fallback to block id) and `$block->classes`.
- Class lists use `@class([...])` (or `$attributes->class(Arr::toCssClasses([...]))` in components): **one array entry per line**, entries grouped and ordered per the WordPress CSS coding standards — display → positioning → box model → colors & typography → other; conditional entries (`'…' => $condition`) come last. Full rules with examples: `../wp-sage-guidelines/references/wp-sage-blade.md` (sibling **wp-sage-guidelines** skill).
- Reusable UI goes through anonymous Blade components (`<x-button>`, `<x-heading>`, `<x-constrained>`), never copy-pasted markup. Variant classes come from enums (`ButtonStyle::class()` → `tw-button--primary`).
- Interactivity via Alpine (`x-data`, `x-show`, `x-collapse`); heavier logic as lazy modules in `resources/js/alpineModules/` loaded through async-alpine — no inline `<script>`.
- Iterate collections with `@each('partials.x.y', $items, 'item')` or `@foreach` over DTOs; escape by default, `{!! !!}` only for trusted WP content (titles, WYSIWYG).

## Editor preview

Optional editor-only view: `resources/views/blocks/preview-<name>.blade.php` — ACF Composer picks it automatically in preview mode. Use when the frontend view depends on runtime context unavailable in the editor.

## Reusable field partials

Shared field structures live in `App\Fields\Partials` as `Log1x\AcfComposer\Partial` classes, parameterized via `$args` (see `Button` partial: optional group wrapper, defaults from enums). Use in a block:

```php
$builder->addPartial(Button::class, ['name' => 'cta', 'label' => __('CTA', 'main')]);
```

Field choices always from enum `cases()` mapped to `label()` — never hardcoded arrays.

## Block CSS

Prefer Tailwind utilities in the view. When a block needs real CSS (WYSIWYG content styling, pseudo-elements, vendor overrides), create `resources/css/blocks/<name>.css` scoped to `.wp-block-<name>` and `@import` it in `app.css`. Classes built dynamically in PHP/enums must be safelisted via `@source inline(...)` in `app.css`.

## New block checklist

1. Class in `app/Blocks/` extending `BaseBlock`, `use AcfFields` if it has fields.
2. `$supports` explicit — disable what the design doesn't use (`align`, `full_height`…).
3. `fields()` with `Builder::make('block_<snake>')`, translated labels, partials for shared structures.
4. `with()` → DTOs/scalars only; `style` via `getStyle()` when supports are on.
5. View in `resources/views/blocks/<kebab>.blade.php` following the view contract and class-grouping rules.
6. Inner blocks: parent `jsx: true` + `allowedBlocks`; child `$parent`.
7. If the block should appear on restricted post types, add `acf/<kebab>` to the relevant allowlist in `config/blocks.php` (`allowedPostBlocks`); top-level ACF blocks pass the core-only filter automatically.
8. Verify in the browser: insert the block in the editor, check preview mode and frontend markup.

## Common mistakes

| Mistake | Fix |
|---|---|
| `get_field()` inside block class or view | `$this->getField()` in `with()`, pass to view |
| Query/`WP_Query` in the view or `with()` inline | Repository method returning DTO collection |
| Block renders but no gap/padding controls | Missing `spacing` in `$supports` / not rendering `@style($style)` |
| InnerBlocks double-wrapped in a div | `acf/blocks/wrap_frontend_innerblocks` filter not disabled |
| Child block insertable anywhere | Missing `$parent = ['acf/<parent>']` |
| Dynamic classes missing on production | Safelist via `@source inline(...)` in `app.css` |
| Untranslated field labels | `__('…', '<textdomain>')` everywhere |
