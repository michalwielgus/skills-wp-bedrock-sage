# PHP Guidelines (WP / Sage 11)

How PHP is written in Michał's Sage themes (`app/` inside the theme). Complements the global standards (SOLID, PSR-12, DI); this file covers the WP/Sage-specific layer.

## General

- New PHP files: `declare(strict_types=1);` (existing Sage scaffolding may lack it — don't mass-retrofit).
- Formatting: Pint, `laravel` preset (`composer.json` script or `pnpm lint:php`, or the theme's own manager if it has a `yarn.lock` or `package-lock.json`).
- Never suppress errors; return `null`/empty collections at WP boundaries instead of letting `false` leak (`get_post($id) ?: null`, `get_the_terms(...) ?: []`).
- All admin/user-facing strings: `__('…', '<textdomain>')`.

## Layers & responsibilities

| Layer | Location | Rules |
|---|---|---|
| Blocks | `app/Blocks/` | Metadata + `fields()` + `with()`; no queries — delegate to repositories |
| Repositories | `app/Repositories/` | The only place `WP_Query`/`get_posts` lives; static methods; return DTOs |
| DTOs | `app/Data/` | spatie/laravel-data; the only shape views/Livewire consume |
| Casts | `app/Data/Cast/` | WP/ACF value normalization (IDs → objects, arrays → DTO collections, strings → enums) |
| Enums | `app/Enums/` | Source of truth for post types, taxonomies, UI variants |
| Fields | `app/Fields/`, `app/Fields/Partials/` | ACF field groups; partials for reused structures |
| Options | `app/Options/` | ACF options pages (`Log1x\AcfComposer\Options`) |
| Composers | `app/View/Composers/` | Bind data to non-block views; DI via constructor |
| Services | `app/Services/` + `app/Providers/` | Hook registration & cross-cutting logic; constructor injection, registered in a provider |
| Common | `app/Common/` | Procedural WP setup (`add_action`/`add_filter`), `require`d from `setup.php` |
| Livewire | `app/Livewire/` | Interactive lists/forms; talk to repositories, never `WP_Query` directly |

Rule of thumb: **WP API calls live at the edges** (Common, repositories, casts, thin DTO accessors). Everything in between passes DTOs, enums, and collections.

## Repositories

- Extend the theme's abstract `WpPostRepository`; configure via statics:

```php
class ProductRepository extends WpPostRepository
{
    public static PostType $postType = PostType::Product;

    public static string $dataObject = ProductData::class;

    public static int $postsPerPage = 12;
}
```

- Add intention-revealing query methods (`getLatestPosts()`, `getByTerms()`) that merge args into `parent::getPosts()` — callers never build `WP_Query` args ad hoc.
- Paginated lists return the `PaginatedQuery` DTO (wraps `WP_Query` + items), consumed by Livewire/pagination components.
- Terms go through `TermRepository` returning `TermData`.

## DTOs (spatie/laravel-data)

- `Data` for objects with behavior, `Dto` for pure value containers.
- Constructor property promotion + cast attributes:

```php
class ButtonLinkData extends Dto
{
    public function __construct(
        #[WithCast(AcfLinkCast::class)]
        public ?AcfLinkData $link = null,
        #[WithCast(EnumCast::class, type: ButtonStyle::class)]
        public ButtonStyle $style = ButtonStyle::Primary,
        #[WithCast(NullableEnumCast::class, enumClass: ButtonIcon::class)]
        public ?ButtonIcon $icon = null,
    ) {}
}
```

- Wrap WP entities, don't copy them: `PostData` holds `public WP_Post $post` (via `WpPostCast`) and exposes lazy, **memoized** accessors:

```php
public function getPermalink(): string
{
    if (! isset($this->permalink)) {
        $this->permalink = get_permalink($this->post);
    }

    return $this->permalink;
}
```

- Defaults make DTOs total: every ACF field may be empty — `?Type = null` or a sensible enum default, never trust the array shape.
- Collections of DTOs from repeaters via a dedicated cast returning `DataCollection`.

## Casts

Every cast defends against ACF's output variety in this order: JSON string → decode; `false`/`null`/`''` → `null`; ID → fetch object; object → pass through; otherwise `null`. Enums from ACF selects: `EnumCast` when required, `NullableEnumCast` with `tryFrom()` when optional.

## Enums

- Backed string enums; the value is the WP identifier (post type slug, taxonomy name, ACF choice value).
- Translated `label()` for admin choices, `class()` for frontend BEM classes, other helpers as needed (`icon()`, `default()`).
- `config/poet.php`, `tax_query` args, ACF choices, and Blade variants all reference the enum — a slug appears in exactly one place.

## Composers & Services

- Composer: `protected static $views` list, dependencies via constructor promotion, `with(): array` returns view data; private helper per non-trivial value.
- Service: plain class, hooks registered in a `registerActions()` method called from its provider's `boot()`; config in `config/*.php`, read via `config('…')`.
- Facades only for genuinely global state (Modal); prefer constructor injection everywhere else.

## Commits

Gitmoji + imperative English subject: `✨ Add product category filters`, `🐛 Fix lightbox container`, `👷 Update build script`.
