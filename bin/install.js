#!/usr/bin/env node
/**
 * Installs the wp-bedrock-sage skill set into ~/.claude:
 *   skills/*     -> ~/.claude/skills/
 *   guidelines/* -> ~/.claude/guidelines/
 *   templates/*  -> ~/.claude/templates/
 *
 * Skills cross-reference each other via ~/.claude paths (e.g. the spawn skill
 * copies boilerplate templates from ~/.claude/skills/wp-sage-boilerplate/),
 * so this flat install — not a plugin sandbox — is the supported layout.
 *
 * Usage:
 *   npx github:michalwielgus/skills-wp-bedrock-sage        # install / update
 *   npx github:michalwielgus/skills-wp-bedrock-sage --list # show what would be installed
 */

'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const CLAUDE_DIR = process.env.CLAUDE_HOME || path.join(os.homedir(), '.claude');

const MAPPINGS = [
  { from: 'skills', to: 'skills' },
  { from: 'guidelines', to: 'guidelines' },
  { from: 'templates', to: 'templates' },
];

const EXECUTABLE = /\.(sh)$|(^|\/)wp$/;
const listOnly = process.argv.includes('--list');

/** @returns {string[]} repo-relative paths of every file under dir */
function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    return entry.isDirectory() ? walk(full) : [full];
  });
}

let installed = 0;

for (const { from, to } of MAPPINGS) {
  const src = path.join(ROOT, from);
  if (!fs.existsSync(src)) continue;

  for (const file of walk(src)) {
    const rel = path.relative(src, file);
    const dest = path.join(CLAUDE_DIR, to, rel);

    if (listOnly) {
      console.log(`${from}/${rel}  ->  ${path.join('~/.claude', to, rel)}`);
      continue;
    }

    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.copyFileSync(file, dest);
    if (EXECUTABLE.test(dest)) {
      fs.chmodSync(dest, 0o755);
    }
    installed++;
  }
}

if (listOnly) process.exit(0);

console.log(`\n✔ Installed ${installed} files into ${CLAUDE_DIR}\n`);
console.log('Skills available in Claude Code:');
for (const skill of fs.readdirSync(path.join(ROOT, 'skills'))) {
  console.log(`  - ${skill}`);
}
console.log('\nStart a new WordPress project by asking Claude Code:');
console.log('  "Postaw mi nowy projekt Bedrock + Sage w Dockerze"');
console.log('\nProject CLAUDE.md + guidelines are snapshotted into each project');
console.log('automatically by bin/up.sh (wp-bedrock-docker skill).');
