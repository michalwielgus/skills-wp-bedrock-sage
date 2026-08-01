---
name: wp-sage-guidelines
description: Use when writing PHP or Blade in a Sage 11 / Bedrock WordPress project to apply Develtio code style — layer responsibilities (blocks, repositories, DTOs, casts, enums), spatie/laravel-data patterns, and Blade/Tailwind @class([...]) grouping per WordPress CSS coding standards. Also holds the project CLAUDE.md template snapshotted into new projects.
---

# WP Sage Guidelines

Shared code-style references for the wp-sage skill family, plus the project
`CLAUDE.md` template. Other wp-sage skills reference this skill as a sibling
directory (`../wp-sage-guidelines/…`).

## Contents

- `references/wp-sage-php.md` — PHP style: `strict_types`, layers &
  responsibilities (Blocks / Repositories / DTOs / Casts / Enums), WP-boundary
  null handling, Pint, textdomain rules.
- `references/wp-sage-blade.md` — Blade & Tailwind: `@class([...])` /
  `Arr::toCssClasses` formatting, one group per line ordered per the WordPress
  CSS coding standards, components, Alpine.
- `templates/CLAUDE-wp-sage.md` — project `CLAUDE.md` template. The
  **wp-bedrock-docker** skill copies it (placeholders filled) into each spawned
  project together with the two references (as `.claude/guidelines/`), so
  conventions travel with the project repo.

## When to load

Load the relevant reference before writing or reviewing PHP (`app/` in the
theme) or Blade (`resources/views/**`) in a Sage 11 project. The other wp-sage
skills point here at the moments that matter; you don't need to preload both
files.
