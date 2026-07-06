---
name: wp-sage-testing
description: Use when writing or setting up tests in a Sage 11 / Acorn WordPress theme — unit tests for enums, DTOs, spatie/laravel-data casts, helpers, services, or when WordPress functions/classes (get_post, WP_Post, WP_Query) block testability.
---

# Testing Sage 11 Themes

## Overview

Sage themes run inside WordPress, but most theme logic (enums, DTOs, casts, helpers, services) is plain PHP and testable without loading WP. Strategy — three layers, cheapest first:

1. **Pure unit** (enums, helpers, value logic): plain Pest, no bootstrapping.
2. **WP-dependent unit** (casts, DTO accessors, services calling WP functions): Pest + Brain Monkey (stubs WP functions) + minimal WP class stubs.
3. **laravel-data pipeline** (`Data::from()`, cast attributes): needs a Laravel container → Orchestra Testbench booting `LaravelDataServiceProvider`.

Full WP integration (real `WP_Query`, block rendering, Livewire) is not unit-tested — verify in the browser, or set up wp-env + wp-phpunit only if the project explicitly needs it.

## Setup (once per theme)

```bash
composer require --dev pestphp/pest brain/monkey orchestra/testbench --with-all-dependencies
vendor/bin/pest --init
```

`composer.json` (theme):

```json
"autoload-dev": {
    "psr-4": { "Tests\\": "tests/" }
},
"scripts": {
    "test": "vendor/bin/pest"
}
```

`tests/Stubs/wp-classes.php` — minimal WP classes (only what tests touch):

```php
<?php

if (! class_exists('WP_Post')) {
    class WP_Post
    {
        public int $ID = 0;
        public string $post_title = '';
        public string $post_type = 'post';
        public string $post_status = 'publish';

        public function __construct(array $attributes = [])
        {
            foreach ($attributes as $key => $value) {
                $this->$key = $value;
            }
        }
    }
}

if (! class_exists('WP_Term')) {
    class WP_Term
    {
        public int $term_id = 0;
        public string $name = '';
        public string $slug = '';
        public string $taxonomy = '';

        public function __construct(array $attributes = [])
        {
            foreach ($attributes as $key => $value) {
                $this->$key = $value;
            }
        }
    }
}
```

`tests/TestCase.php` — Testbench + laravel-data:

```php
<?php

declare(strict_types=1);

namespace Tests;

use Orchestra\Testbench\TestCase as BaseTestCase;
use Spatie\LaravelData\LaravelDataServiceProvider;

abstract class TestCase extends BaseTestCase
{
    protected function getPackageProviders($app): array
    {
        return [
            LaravelDataServiceProvider::class,
        ];
    }
}
```

`tests/Pest.php`:

```php
<?php

use Brain\Monkey;

require_once __DIR__ . '/Stubs/wp-classes.php';

uses(Tests\TestCase::class)
    ->beforeEach(fn () => Monkey\setUp())
    ->afterEach(fn () => Monkey\tearDown())
    ->in('Unit', 'Feature');
```

`phpunit.xml`: testsuites `Unit` (`tests/Unit`) and `Feature` (`tests/Feature`).

## Layer 1 — pure unit

```php
<?php

use App\Enums\ButtonStyle;

it('maps every button style to a BEM class', function () {
    foreach (ButtonStyle::cases() as $style) {
        expect($style->class())->toBe('tw-button--' . $style->value);
    }
});
```

Enum `label()` calls `__()` — stub it globally, since Brain Monkey only auto-stubs after `Monkey\setUp()`:

```php
use Brain\Monkey\Functions;

it('provides translated labels for ACF choices', function () {
    Functions\when('__')->returnArg();

    expect(ButtonStyle::Primary->label())->toBe('Primary');
});
```

## Layer 2 — WP functions via Brain Monkey

```php
<?php

use App\Helpers\ThemeHelper;
use Brain\Monkey\Functions;

it('formats a phone link for screen readers', function () {
    Functions\when('__')->returnArg();

    expect(ThemeHelper::parsePhone('tel:+48 123 456 789'))
        ->toBe('tel:+48123456789');
});
```

`Functions\when()` for stubs, `Functions\expect()` when the call itself is the assertion (`->once()->with(...)->andReturn(...)`). Hooks: `Actions\expectAdded('init')`, `Filters\expectApplied('...')`.

Do not test `Spatie\LaravelData\Casts\Cast` implementations by calling `cast()` directly — `DataProperty`/`CreationContext` are internal and painful to construct. Exercise casts through `Data::from()` (layer 3).

## Layer 3 — laravel-data DTOs

`Data::from()` resolves casts through the container, so these tests rely on the Testbench `TestCase` from setup:

```php
<?php

use App\Data\ButtonLinkData;
use App\Enums\ButtonStyle;
use Brain\Monkey\Functions;

it('creates button data from an ACF group with defaults', function () {
    $data = ButtonLinkData::from([
        'link' => ['url' => 'https://example.com', 'title' => 'Go', 'target' => ''],
        'style' => 'outline',
        'size' => '',
        'icon' => null,
    ]);

    expect($data->style)->toBe(ButtonStyle::Outline)
        ->and($data->icon)->toBeNull()
        ->and($data->link->url)->toBe('https://example.com');
});
```

DTO accessors wrapping WP template functions combine both layers:

```php
it('memoizes the permalink', function () {
    Functions\expect('get_permalink')->once()->andReturn('https://example.com/post');

    $data = new PostData(new WP_Post(['ID' => 1]));

    $data->getPermalink();

    expect($data->getPermalink())->toBe('https://example.com/post');
});
```

## What to test vs skip

| Test | Skip (verify in browser) |
|---|---|
| Enums: `label()`, `class()`, choice mappings | Block `fields()` definitions (ACF structure) |
| Casts: every input shape → expected output | Blade views / markup |
| DTOs: creation from ACF arrays, memoization, edge cases (empty fields) | Repositories hitting real `WP_Query` |
| Services with injected dependencies (mock collaborators) | Livewire components (need full WP + Acorn boot) |
| Helpers: parsing, formatting (`parsePhone`, byte formats) | View composers |

Design rule feeding testability: keep WP calls at the edges (casts, repositories, thin accessors); everything between takes DTOs/scalars in and returns DTOs/scalars out — that middle is what you test.

## Common mistakes

| Mistake | Fix |
|---|---|
| `Error: Class "WP_Post" not found` | Load `tests/Stubs/wp-classes.php` in `Pest.php` |
| `Call to undefined function get_post()` | `Monkey\setUp()` missing (check `Pest.php` hooks) or function called before `when()` stub |
| `Data::from()` throws container/binding errors | Test must use the Testbench `TestCase` with `LaravelDataServiceProvider` |
| Brain Monkey expectations never verified | `Monkey\tearDown()` missing in `afterEach` |
| Testing ACF field definitions structurally | Low value — assert behavior of `with()` data instead |
