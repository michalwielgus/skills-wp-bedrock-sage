<?php

declare(strict_types=1);

namespace App\Data\Cast;

use Spatie\LaravelData\Casts\Cast;
use Spatie\LaravelData\Support\Creation\CreationContext;
use Spatie\LaravelData\Support\DataProperty;
use WP_Post;

class WpPostCast implements Cast
{
    public function cast(DataProperty $property, mixed $value, array $properties, CreationContext $context): mixed
    {
        if (is_string($value)) {
            $value = json_decode($value, true);
        }

        if ($value === false || $value === null) {
            return null;
        }

        if (is_int($value)) {
            return get_post($value) ?: null;
        }

        if ($value instanceof WP_Post) {
            return $value;
        }

        return null;
    }
}
