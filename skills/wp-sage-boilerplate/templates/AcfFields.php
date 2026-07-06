<?php

declare(strict_types=1);

namespace App\Blocks\Traits;

use Illuminate\Support\Arr;

trait AcfFields
{
    protected function getField(string $field): mixed
    {
        if (! isset($this->block)) {
            return null;
        }

        if (! isset($this->block->acfMeta)) {
            $this->block->acfMeta = get_fields();
        }

        return Arr::get($this->block->acfMeta, $field, null);
    }
}
