<?php

declare(strict_types=1);

namespace App\Data\Cast;

use BackedEnum;
use Spatie\LaravelData\Casts\Cast;
use Spatie\LaravelData\Support\Creation\CreationContext;
use Spatie\LaravelData\Support\DataProperty;

class NullableEnumCast implements Cast
{
    public function __construct(
        protected string $enumClass
    ) {}

    public function cast(DataProperty $property, mixed $value, array $properties, CreationContext $context): mixed
    {
        if ($value instanceof BackedEnum) {
            return $value;
        }

        if ($value === null || $value === '' || $value === false) {
            return null;
        }

        return $this->enumClass::tryFrom($value);
    }
}
