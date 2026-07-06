<?php

declare(strict_types=1);

namespace App\Data;

use Illuminate\Support\Collection;
use Spatie\LaravelData\Data;
use WP_Query;

class PaginatedQuery extends Data
{
    public function __construct(
        public WP_Query $query,
        public Collection $items,
    ) {}

    public function hasPages(): bool
    {
        return $this->query->max_num_pages > 1;
    }

    public function totalPages(): int
    {
        return $this->query->max_num_pages;
    }

    public function currentPage(): int
    {
        return $this->query->get('paged', 1);
    }

    public function onFirstPage(): bool
    {
        return $this->currentPage() === 1;
    }

    public function onLastPage(): bool
    {
        return $this->currentPage() === $this->totalPages();
    }
}
