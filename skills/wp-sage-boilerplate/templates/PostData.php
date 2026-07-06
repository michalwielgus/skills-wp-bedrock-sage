<?php

declare(strict_types=1);

namespace App\Data;

use App\Data\Cast\WpPostCast;
use App\Enums\Taxonomy;
use Illuminate\Support\Collection;
use Spatie\LaravelData\Attributes\WithCast;
use Spatie\LaravelData\Data;
use WP_Post;

class PostData extends Data
{
    protected string $permalink;

    protected int $thumbnailId;

    protected Collection $categories;

    public function __construct(
        #[WithCast(WpPostCast::class)]
        public WP_Post $post
    ) {}

    public function getTitle(): string
    {
        return get_the_title($this->post);
    }

    public function getPermalink(): string
    {
        if (! isset($this->permalink)) {
            $this->permalink = get_permalink($this->post);
        }

        return $this->permalink;
    }

    public function getThumbnailId(): int
    {
        if (! isset($this->thumbnailId)) {
            $this->thumbnailId = get_post_thumbnail_id($this->post) ?: 0;
        }

        return $this->thumbnailId;
    }

    public function getCategories(): Collection
    {
        if (! isset($this->categories)) {
            $this->categories = collect(get_the_terms($this->post->ID, Taxonomy::Category->value) ?: []);
        }

        return $this->categories;
    }

    public function getDatetime(string $format = 'd.m.Y'): string
    {
        return get_the_date($format, $this->post);
    }
}
