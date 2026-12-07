import test from 'node:test'
import assert from 'node:assert/strict'
import {
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

import {
  applyPlan,
  findBaselineDrift,
  mergeJsonObjects,
  parseJsonc,
  planEntry,
} from './json-merge.mjs'

test('parseJsonc preserves URLs inside strings while stripping comments and trailing commas', () => {
  const src = `
  // Zed header comment
  {
    "context_servers": {
      "supabase": {
        "url": "https://mcp.supabase.com/mcp", // inline comment
      },
    },
    /* block
       comment */
    "vim_mode": true,
  }
  `
  const parsed = parseJsonc(src)
  assert.equal(parsed.context_servers.supabase.url, 'https://mcp.supabase.com/mcp')
  assert.equal(parsed.vim_mode, true)
})

test('mergeJsonObjects preserves machine-local keys and unions configured array paths', () => {
  const existing = {
    colorScheme: 'light',
    trustedWorkspaces: ['/home/phage/work/local-only'],
    permissions: {
      allow: ['command(local-cmd)', 'command(git status)'],
    },
  }
  const overlay = {
    colorScheme: 'dark',
    permissions: {
      allow: ['command(git status)', 'command(ls)'],
    },
  }

  const merged = mergeJsonObjects(existing, overlay, ['permissions.allow'])
  assert.equal(merged.colorScheme, 'dark')
  assert.deepEqual(merged.trustedWorkspaces, ['/home/phage/work/local-only'])
  assert.deepEqual(merged.permissions.allow, [
    'command(local-cmd)',
    'command(git status)',
    'command(ls)',
  ])
})

test('findBaselineDrift reports missing/changed baseline keys and ignores machine-local extras', () => {
  const overlay = {
    theme: 'dark',
    permissions: { allow: ['a', 'b'] },
  }
  const compliant = {
    theme: 'dark',
    lastChangelogVersion: '1.9.0',
    permissions: { allow: ['local', 'b', 'a'] },
  }
  assert.deepEqual(findBaselineDrift(compliant, overlay, ['permissions.allow']), [])

  const drifted = {
    theme: 'light',
    permissions: { allow: ['a'] },
  }
  const drifts = findBaselineDrift(drifted, overlay, ['permissions.allow'])
  assert.equal(drifts.length, 2)
  assert.match(drifts[0], /theme/)
  assert.match(drifts[1], /permissions\.allow/)
})

test('planEntry + applyPlan atomically replaces symlink without mutating repo source and enforces mode', () => {
  const root = mkdtempSync(join(tmpdir(), 'dotfiles-json-merge-'))
  try {
    const repoRoot = join(root, 'repo')
    const homeDir = join(root, 'home')
    mkdirSync(join(repoRoot, 'gemini'), { recursive: true })
    mkdirSync(join(homeDir, '.gemini', 'antigravity-cli'), { recursive: true })

    const baseFile = join(repoRoot, 'gemini', 'settings.base.json')
    writeFileSync(
      baseFile,
      JSON.stringify({ colorScheme: 'dark', permissions: { allow: ['command(ls)'] } }, null, 2),
    )

    const oldRepoTarget = join(repoRoot, 'gemini', 'old-symlink-target.json')
    const oldContent = JSON.stringify({
      colorScheme: 'light',
      trustedWorkspaces: ['/home/phage/work/linden-only'],
      permissions: { allow: ['command(local)'] },
    })
    writeFileSync(oldRepoTarget, oldContent)

    const liveTarget = join(homeDir, '.gemini', 'antigravity-cli', 'settings.json')
    symlinkSync(oldRepoTarget, liveTarget)

    const entry = {
      name: 'gemini',
      base: 'gemini/settings.base.json',
      target: '~/.gemini/antigravity-cli/settings.json',
      unionArrays: ['permissions.allow'],
      mode: '0600',
    }

    const plan1 = planEntry(entry, { repoRoot, homeDir })
    assert.equal(plan1.status, 'replace-symlink')

    applyPlan([plan1])

    // Symlink target in repo must remain completely untouched
    assert.equal(readFileSync(oldRepoTarget, 'utf8'), oldContent)

    // Live target must now be a regular 0600 file with merged contents
    const st = lstatSync(liveTarget)
    assert.equal(st.isSymbolicLink(), false)
    assert.equal(st.mode & 0o777, 0o600)

    const merged = JSON.parse(readFileSync(liveTarget, 'utf8'))
    assert.equal(merged.colorScheme, 'dark')
    assert.deepEqual(merged.trustedWorkspaces, ['/home/phage/work/linden-only'])
    assert.deepEqual(merged.permissions.allow, ['command(local)', 'command(ls)'])

    // Re-planning must be a clean no-op
    const plan2 = planEntry(entry, { repoRoot, homeDir })
    assert.equal(plan2.status, 'ok')
    assert.deepEqual(plan2.drifts, [])

    // Simulating app writing without trailing newline + adding extra local key stays OK
    writeFileSync(
      liveTarget,
      JSON.stringify({ ...merged, trustedWorkspaces: [...merged.trustedWorkspaces, '/tmp/x'] }),
      { mode: 0o600 },
    )
    const plan3 = planEntry(entry, { repoRoot, homeDir })
    assert.equal(plan3.status, 'ok')
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
