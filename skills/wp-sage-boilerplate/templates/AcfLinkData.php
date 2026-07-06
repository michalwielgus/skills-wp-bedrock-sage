<?php

declare(strict_types=1);

namespace App\Data;

use Spatie\LaravelData\Dto;

class AcfLinkData extends Dto
{
    public function __construct(
        public string $title = '',
        public string $url = '',
        public ?string $target = null,
        public ?string $rel = null,
    ) {}
}
