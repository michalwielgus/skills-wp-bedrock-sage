<?php

declare(strict_types=1);

namespace App\Data\Cast;

use App\Data\AcfLinkData;
use Spatie\LaravelData\Casts\Cast;
use Spatie\LaravelData\Support\Creation\CreationContext;
use Spatie\LaravelData\Support\DataProperty;

class AcfLinkCast implements Cast
{
    public function cast(DataProperty $property, mixed $value, array $properties, CreationContext $context): mixed
    {
        if (is_string($value)) {
            $value = json_decode($value, true);
        }

        if ($value === false || $value === null || ! is_array($value)) {
            return null;
        }

        return AcfLinkData::from($value);
    }
}
