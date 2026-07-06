<?php

declare(strict_types=1);

namespace App\Blocks\Abstract;

use Illuminate\Support\Arr;
use Log1x\AcfComposer\Block;

abstract class BaseBlock extends Block
{
    /**
     * The block category. Adjust per project (must exist in config/blocks.php customCategories).
     *
     * @var string
     */
    public $category = 'theme';

    /**
     * The block icon.
     *
     * @var string|array
     */
    public $icon = 'screenoptions';

    /**
     * The block post type allow list.
     *
     * @var array
     */
    public $post_types = [];

    /**
     * The default block mode.
     *
     * @var string
     */
    public $mode = 'preview';

    public function getClasses(): string
    {
        $classes = collect(explode(' ', parent::getClasses()));
        $background = Arr::dot(Arr::get($this->block->style ?? [], 'background', []));

        if (! empty(Arr::get($background, 'backgroundImage.url'))) {
            $classes->add('has-background-image');
        }

        return $classes->filter()->implode(' ');
    }

    /**
     * Get block style property from Gutenberg settings.
     */
    public function getStyle(): string
    {
        $styleSettings = $this->block->style ?? [];
        $backgroundSettings = Arr::pull($styleSettings, 'background', []);

        $style = array_map(fn ($setting) => $this->computeStyle($setting), $styleSettings);

        if (isset($this->block->backgroundColor)) {
            $style[] = "background-color: var(--wp--preset--color--{$this->block->backgroundColor})";
        }

        if (isset($this->block->textColor)) {
            $style[] = "color: var(--wp--preset--color--{$this->block->textColor})";
        }

        $style[] = $this->getBackgroundStyles($backgroundSettings);

        return implode(';', $style);
    }

    /**
     * Compute style from Gutenberg settings.
     */
    protected function computeStyle(array $setting): string
    {
        $properties = Arr::dot($setting);

        $styles = array_map(
            fn ($value, $property) => $this->getPropertyName($property) . ':' . $this->getPropertyValue($value),
            array_values($properties),
            array_keys($properties)
        );

        return implode(';', $styles);
    }

    protected function getBackgroundStyles(array $settings): string
    {
        $settings = Arr::dot($settings);

        $url = Arr::get($settings, 'backgroundImage.url', '');
        $size = Arr::get($settings, 'backgroundSize', '');
        $position = Arr::get($settings, 'backgroundPosition', '');

        return Arr::toCssStyles([
            '--bg-image: url(' . $url . ')' => ! empty($url),
            '--bg-size: ' . $size => ! empty($size),
            '--bg-position: ' . $position => ! empty($position),
        ]);
    }

    protected function getPropertyName(string $property): string
    {
        $propertyMap = [
            'blockGap' => '--block-gap',
            'blockGap-top' => '--block-gap-y',
            'blockGap-left' => '--block-gap-x',
            'text' => 'color',
        ];

        $property = str_replace('.', '-', $property);

        return Arr::get($propertyMap, $property, $property);
    }

    /**
     * Resolve a Gutenberg style value, unwrapping `var:` preset tokens.
     */
    protected function getPropertyValue(string $value): string
    {
        $prefix = 'var:';

        if (str_starts_with($value, $prefix)) {
            $unwrapped = str_replace('|', '--', substr($value, strlen($prefix)));

            return "var(--wp--$unwrapped)";
        }

        return $value;
    }

    /**
     * Get theme gradients from theme.json, keyed by slug.
     */
    protected function getThemeGradients(): array
    {
        $settings = wp_get_global_settings();

        return collect(Arr::get($settings, 'color.gradients.theme', []))
            ->mapWithKeys(fn ($gradient) => [$gradient['slug'] => $gradient['gradient']])
            ->all();
    }

    /**
     * Get gradient choices for an ACF select field.
     */
    protected function getGradientChoices(): array
    {
        $settings = wp_get_global_settings();

        return collect(Arr::get($settings, 'color.gradients.theme', []))
            ->mapWithKeys(fn ($gradient) => [$gradient['slug'] => $gradient['name']])
            ->all();
    }

    /**
     * Get gradient value from slug or return default.
     */
    protected function getGradientValue(?string $gradientSlug, ?string $default = null): ?string
    {
        if (! $gradientSlug) {
            return $default;
        }

        return Arr::get($this->getThemeGradients(), $gradientSlug, $gradientSlug);
    }
}
