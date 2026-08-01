# Design: skills-CLI-installable package

Date: 2026-08-02
Status: approved-pending-review

## Goal

Make this repo installable the standard way skill packages are installed
(e.g. `mattpocock/skills`): via the [skills CLI](https://skills.sh)
(`npx skills@latest add michalwielgus/skills-wp-bedrock-sage`), which itself
provides the interactive selection of **which skills**, **which agents**
(Claude Code, Cursor, Codex, …) and **project vs global (`-g`)** install.
We ship no installer of our own.

## Decisions (confirmed with Michał)

1. **Single install path: skills CLI only.** Remove `bin/install.js`,
   `package.json`, and `.claude-plugin/` (marketplace + plugin manifest).
2. **Shared guidelines become a sixth skill: `wp-sage-guidelines`.**
   Root-level `guidelines/` and `templates/CLAUDE-wp-sage.md` move inside it.
3. **No `~/.claude/…` references anywhere.** All cross-skill references use
   relative sibling paths.

## Why sibling paths are safe

The skills CLI copies each selected skill directory **in full** (including
`templates/`, `references/`) into one canonical skills directory and
symlinks/copies them side by side per agent (`.claude/skills/<name>` for
Claude Code project install, `~/.claude/skills/<name>` global, other dirs
for other agents). In every layout, installed skills are siblings, so
`../wp-sage-guidelines/references/wp-sage-blade.md` resolves from any other
skill's directory — regardless of agent, scope, or symlink vs `--copy` mode.

## Target structure

```
skills/
  wp-sage-guidelines/            ← NEW
    SKILL.md                     (when to load; contents inventory)
    references/wp-sage-php.md    (moved from guidelines/)
    references/wp-sage-blade.md  (moved from guidelines/)
    templates/CLAUDE-wp-sage.md  (moved from templates/)
  wp-sage-boilerplate/
  wp-sage-blocks/
  wp-bedrock-docker/
  wp-sage-testing/
  wp-theme-design-system/
LICENSE
README.md                        (rewritten install section)
docs/superpowers/specs/…         (this doc)
```

Deleted: `bin/`, `package.json`, `.claude-plugin/`, root `guidelines/`,
root `templates/`.

## Reference rewrites

| File | Old | New |
| --- | --- | --- |
| `wp-sage-boilerplate/SKILL.md` | `~/.claude/guidelines/wp-sage-{php,blade}.md` | `../wp-sage-guidelines/references/wp-sage-{php,blade}.md` |
| `wp-sage-blocks/SKILL.md` (×2) | `~/.claude/guidelines/wp-sage-blade.md` | `../wp-sage-guidelines/references/wp-sage-blade.md` |
| `wp-bedrock-docker/SKILL.md` | `TPL=~/.claude/skills/wp-sage-boilerplate/templates` | `TPL="$(dirname of this skill)/../wp-sage-boilerplate/templates"` — SKILL.md instructs Claude to resolve the path from the skill's own directory at runtime |
| `wp-bedrock-docker/SKILL.md` (verification section) | snapshot wording referencing `~/.claude/templates` + `~/.claude/guidelines` | new snapshot step, see below |

Each rewritten reference gets a one-line graceful-degradation note:
*"sibling skill; if not installed, follow the summary rules in this SKILL.md."*

## `up.sh`: snapshot step moves out

`up.sh` currently copies `$HOME/.claude/templates/CLAUDE-wp-sage.md` →
project `CLAUDE.md` and `$HOME/.claude/guidelines/wp-sage-*.md` →
`.claude/guidelines/` (section 2a). That breaks under project-scope or
non-Claude installs.

Change: **delete section 2a from `up.sh`** (it stays pure infra) and add an
explicit spawn step to `wp-bedrock-docker/SKILL.md`: after spawning, Claude
copies from the sibling `wp-sage-guidelines` skill:

- `templates/CLAUDE-wp-sage.md` → project `CLAUDE.md` (fill placeholders)
- `references/wp-sage-*.md` → project `.claude/guidelines/`

Both committed with the initial commit, exactly as today. Projects remain
self-contained snapshots; only the source location changes. If
`wp-sage-guidelines` is not installed, the step is skipped with a notice.

`CLAUDE-wp-sage.md` itself keeps pointing at project-local
`.claude/guidelines/` — already path-independent.

## New skill: `wp-sage-guidelines`

`SKILL.md` frontmatter description: load when writing PHP or Blade in a
Sage 11 / Bedrock project to apply Develtio code style (layers,
repositories, DTOs, casts, enums; `@class([...])` grouping per WP CSS
standards). Body: short inventory of the two references and the CLAUDE.md
template, and a note that other wp-sage skills reference it as a sibling.

## README rewrite

- Install: `npx skills@latest add michalwielgus/skills-wp-bedrock-sage`
  (interactive), plus non-interactive example
  (`-s '*' -a claude-code -y`, `-g` for global).
- Skill table gains a **"pairs with"** column: blocks → guidelines,
  boilerplate; docker → boilerplate, guidelines; boilerplate → guidelines.
  The CLI does not enforce dependencies — documented instead, and every
  skill degrades gracefully.

## Verification

1. `npx skills add ./ --list` shows all six skills.
2. Test install into a temp project (`-s '*' -a claude-code -y`), confirm
   full folders (templates included) land as siblings.
3. `grep -rn '~/.claude\|\$HOME/.claude' skills/` returns nothing.
4. Spawn-flow dry read of `wp-bedrock-docker/SKILL.md`: every referenced
   path exists relative to the installed layout.
