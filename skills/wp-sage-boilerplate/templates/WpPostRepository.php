<?php

declare(strict_types=1);

namespace App\Repositories\Abstracts;

use App\Data\PaginatedQuery;
use App\Data\PostData;
use App\Enums\PostType;
use App\Enums\Taxonomy;
use Illuminate\Support\Collection;
use Spatie\LaravelData\Data;
use WP_Post;
use WP_Query;

abstract class WpPostRepository
{
    public static PostType $postType = PostType::Post;

    public static Taxonomy $defaultTaxonomy = Taxonomy::Category;

    public static string $dataObject = PostData::class;

    public static int $postsPerPage = 9;

    public static function getPost(int|WP_Post $post): Data
    {
        return call_user_func(static::$dataObject . '::from', ['post' => $post]);
    }

    public static function getPosts(array $args = []): Collection
    {
        $args = array_merge([
            'post_type' => static::$postType->value,
            'posts_per_page' => static::$postsPerPage,
        ], $args);

        $query = new WP_Query($args);

        if (! $query->have_posts()) {
            return collect();
        }

        return collect($query->posts)->map(function ($post) {
            if (is_int($post)) {
                $post = get_post($post);
            }

            return $post ? static::getPost($post) : null;
        })->filter();
    }

    public static function getPaginatedPosts(array $args = []): PaginatedQuery
    {
        $args = array_merge([
            'post_type' => static::$postType->value,
            'posts_per_page' => static::$postsPerPage,
        ], $args);

        $query = new WP_Query($args);

        $posts = collect($query->posts ?: [])->map(function ($post) {
            if (is_int($post)) {
                $post = get_post($post);
            }

            return $post ? static::getPost($post) : null;
        })->filter();

        return PaginatedQuery::from([
            'query' => $query,
            'items' => $posts,
        ]);
    }

    public static function getByTerms(array $terms = [], ?Taxonomy $taxonomy = null, array $args = []): Collection
    {
        return static::getPosts(array_merge(
            [
                'tax_query' => [
                    [
                        [
                            'taxonomy' => $taxonomy ? $taxonomy->value : static::$defaultTaxonomy->value,
                            'terms' => $terms,
                            'field' => 'term_id',
                        ],
                    ],
                ],
            ],
            $args
        ));
    }
}
