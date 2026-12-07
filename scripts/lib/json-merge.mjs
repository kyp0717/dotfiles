#!/usr/bin/env node
/**
 * json-merge.mjs — declarative JSON/JSONC baseline reconciler for app-mutated
 * settings files (e.g. gemini/agy, pi, zed).
 *
 * Keeps portable baseline keys in ~/dotfiles while preserving machine-local
 * state on disk (trustedWorkspaces, changelog versions, local packages, etc.).
 *
 * Semantics:
 *   - Recursive object merge: overlay (repo base) enforces portable keys;
 *     unrelated keys on disk are preserved untouched.
 *   - unionArrays: array dot-paths (e.g. "permissions.allow") preserve all
 *     existing items and append any missing baseline items.
 *   - Semantic compliance check: if the live file is already a regular file
 *     with acceptable permissions and satisfies every baseline key/array item,
 *     both --check and apply treat it as OK (no spurious churn from key
 *     reordering, missing trailing newlines, or Zed JSONC comments).
 *   - Atomic writes: temp file in target directory + renameSync, safely
 *     converting legacy stow symlinks into regular files without mutating
 *     the repo target.
 */

import {
  chmodSync,
  lstatSync,
  mkdirSync,
  readFileSync,
  renameSync,
  unlinkSync,
  writeFileSync,
} from 'node:fs'
import { randomBytes } from 'node:crypto'
import { dirname, isAbsolute, join, resolve } from 'node:path'
import { homedir } from 'node:os'
import { fileURLToPath } from 'node:url'

/**
 * Strip JSONC comments (// and block comments) and trailing commas outside string
 * literals so standard JSON.parse can read Zed settings safely without
 * corrupting URLs like "https://...".
 */
export function stripJsonc(input) {
  let out = ''
  let i = 0
  const n = input.length
  let inString = false

  while (i < n) {
    const ch = input[i]
    const next = i + 1 < n ? input[i + 1] : ''

    if (inString) {
      out += ch
      if (ch === '\\' && i + 1 < n) {
        out += next
        i += 2
        continue
      }
      if (ch === '"') {
        inString = false
      }
      i += 1
      continue
    }

    if (ch === '"') {
      inString = true
      out += ch
      i += 1
      continue
    }

    // Line comment
    if (ch === '/' && next === '/') {
      i += 2
      while (i < n && input[i] !== '\n') i += 1
      continue
    }

    // Block comment
    if (ch === '/' && next === '*') {
      i += 2
      while (i < n && !(input[i] === '*' && input[i + 1] === '/')) i += 1
      i += 2
      continue
    }

    out += ch
    i += 1
  }

  // Second pass: remove trailing commas before } or ] outside strings.
  let cleaned = ''
  inString = false
  for (let j = 0; j < out.length; j += 1) {
    const ch = out[j]
    if (inString) {
      cleaned += ch
      if (ch === '\\' && j + 1 < out.length) {
        cleaned += out[j + 1]
        j += 1
        continue
      }
      if (ch === '"') inString = false
      continue
    }
    if (ch === '"') {
      inString = true
      cleaned += ch
      continue
    }
    if (ch === ',') {
      let k = j + 1
      while (k < out.length && /\s/.test(out[k])) k += 1
      if (out[k] === '}' || out[k] === ']') {
        continue
      }
    }
    cleaned += ch
  }

  return cleaned
}

export function parseJsonc(raw, label = 'input') {
  const trimmed = raw.trim()
  if (trimmed === '') return {}
  try {
    const parsed = JSON.parse(stripJsonc(trimmed))
    if (!isPlainObject(parsed)) {
      throw new Error('top-level JSON value must be an object')
    }
    return parsed
  } catch (err) {
    throw new Error(`parse ${label}: ${err.message}`)
  }
}

export function isPlainObject(v) {
  return v !== null && typeof v === 'object' && !Array.isArray(v)
}

function canonicalKey(v) {
  if (Array.isArray(v)) {
    return '[' + v.map(canonicalKey).join(',') + ']'
  }
  if (isPlainObject(v)) {
    const keys = Object.keys(v).sort()
    return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonicalKey(v[k])).join(',') + '}'
  }
  return JSON.stringify(v)
}

export function deepEqual(a, b) {
  return canonicalKey(a) === canonicalKey(b)
}

function unionArrays(baseArr, overlayArr) {
  const out = []
  const seen = new Set()
  const add = (item) => {
    const key = canonicalKey(item)
    if (seen.has(key)) return
    seen.add(key)
    out.push(item)
  }
  for (const item of baseArr) add(item)
  for (const item of overlayArr) add(item)
  return out
}

export function mergeJsonObjects(existing, overlay, unionPaths = [], prefix = '') {
  const unionSet = unionPaths instanceof Set ? unionPaths : new Set(unionPaths)
  const out = { ...existing }

  for (const [k, ov] of Object.entries(overlay)) {
    const path = prefix ? `${prefix}.${k}` : k
    const hasExisting = Object.prototype.hasOwnProperty.call(out, k)

    if (!hasExisting) {
      out[k] = structuredClone(ov)
      continue
    }

    const bv = out[k]
    if (isPlainObject(bv) && isPlainObject(ov)) {
      out[k] = mergeJsonObjects(bv, ov, unionSet, path)
      continue
    }

    if (unionSet.has(path) && Array.isArray(bv) && Array.isArray(ov)) {
      out[k] = unionArrays(bv, ov)
      continue
    }

    out[k] = structuredClone(ov)
  }

  return out
}

/**
 * Return a list of dot-path drift descriptions where existing does not satisfy
 * the portable baseline overlay.
 */
export function findBaselineDrift(existing, overlay, unionPaths = [], prefix = '') {
  const unionSet = unionPaths instanceof Set ? unionPaths : new Set(unionPaths)
  const drifts = []

  for (const [k, ov] of Object.entries(overlay)) {
    const path = prefix ? `${prefix}.${k}` : k
    if (!Object.prototype.hasOwnProperty.call(existing, k)) {
      drifts.push(`${path} (missing)`)
      continue
    }
    const bv = existing[k]
    if (isPlainObject(bv) && isPlainObject(ov)) {
      drifts.push(...findBaselineDrift(bv, ov, unionSet, path))
      continue
    }
    if (unionSet.has(path) && Array.isArray(bv) && Array.isArray(ov)) {
      const present = new Set(bv.map(canonicalKey))
      const missingCount = ov.filter((item) => !present.has(canonicalKey(item))).length
      if (missingCount > 0) {
        drifts.push(`${path} (missing ${missingCount} baseline item(s))`)
      }
      continue
    }
    if (!deepEqual(bv, ov)) {
      drifts.push(`${path} (differs)`)
    }
  }

  return drifts
}

function parseMode(rawMode, fallback = 0o644) {
  if (rawMode === undefined || rawMode === null || rawMode === '') return fallback
  if (typeof rawMode === 'number') return rawMode
  const parsed = Number.parseInt(String(rawMode), 8)
  if (Number.isNaN(parsed)) {
    throw new Error(`invalid file mode: ${rawMode}`)
  }
  return parsed
}

function expandHome(p, homeDir) {
  if (p === '~') return homeDir
  if (p.startsWith('~/')) return join(homeDir, p.slice(2))
  return p
}

function writeFileAtomic(targetPath, content, mode) {
  const dir = dirname(targetPath)
  mkdirSync(dir, { recursive: true })
  const tmpName = `.settings-merge-${process.pid}-${randomBytes(6).toString('hex')}.tmp`
  const tmpPath = join(dir, tmpName)
  try {
    writeFileSync(tmpPath, content, { mode })
    chmodSync(tmpPath, mode)
    renameSync(tmpPath, targetPath)
  } catch (err) {
    try {
      unlinkSync(tmpPath)
    } catch {
      // ignore cleanup errors
    }
    throw err
  }
}

export function planEntry(entry, { repoRoot, homeDir = homedir() }) {
  const basePath = isAbsolute(entry.base) ? entry.base : resolve(repoRoot, entry.base)
  const targetPath = expandHome(entry.target, homeDir)
  const unionPaths = Array.isArray(entry.unionArrays) ? entry.unionArrays : []
  const specMode = parseMode(entry.mode, 0o644)

  const overlay = parseJsonc(readFileSync(basePath, 'utf8'), basePath)

  let exists = false
  let isSymlink = false
  let actualMode = null
  let existing = {}

  try {
    const st = lstatSync(targetPath)
    exists = true
    isSymlink = st.isSymbolicLink()
    if (!isSymlink) {
      actualMode = st.mode & 0o777
    }
    try {
      const raw = readFileSync(targetPath, 'utf8')
      existing = parseJsonc(raw, targetPath)
    } catch (readErr) {
      if (isSymlink && readErr.code === 'ENOENT') {
        existing = {}
      } else {
        throw readErr
      }
    }
  } catch (err) {
    if (err.code !== 'ENOENT') throw err
  }

  const desiredObj = mergeJsonObjects(existing, overlay, unionPaths)
  const desiredContent = JSON.stringify(desiredObj, null, 2) + '\n'
  const drifts = exists ? findBaselineDrift(existing, overlay, unionPaths) : ['file missing']

  // Never loosen an existing 0600 file to 0644; tighten if spec requires stricter perms.
  let desiredMode = specMode
  if (exists && !isSymlink && actualMode === 0o600 && specMode === 0o644) {
    desiredMode = 0o600
  }
  const modeTooOpen =
    exists && !isSymlink && actualMode !== null && (actualMode & ~desiredMode) !== 0

  let status = 'ok'
  if (!exists) {
    status = 'create'
  } else if (isSymlink) {
    status = 'replace-symlink'
  } else if (drifts.length > 0 || modeTooOpen) {
    status = 'update'
  }

  if (modeTooOpen) {
    drifts.push(
      `mode ${actualMode.toString(8).padStart(4, '0')} -> ${desiredMode.toString(8).padStart(4, '0')}`,
    )
  }

  return {
    name: entry.name || entry.base,
    basePath,
    targetPath,
    status,
    drifts,
    desiredMode,
    desiredContent,
  }
}

export function applyPlan(plans) {
  for (const plan of plans) {
    if (plan.status === 'ok') continue
    writeFileAtomic(plan.targetPath, plan.desiredContent, plan.desiredMode)
  }
}

function runCli(argv) {
  let manifestPath = null
  let repoRoot = null
  let homeDir = homedir()
  let checkOnly = false
  let dryRun = false

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i]
    if (arg === '--check') {
      checkOnly = true
    } else if (arg === '--dry-run') {
      dryRun = true
    } else if (arg === '--manifest' && i + 1 < argv.length) {
      manifestPath = argv[++i]
    } else if (arg === '--repo' && i + 1 < argv.length) {
      repoRoot = argv[++i]
    } else if (arg === '--home' && i + 1 < argv.length) {
      homeDir = argv[++i]
    } else if (arg === '-h' || arg === '--help') {
      console.log(
        'Usage: json-merge.mjs --manifest <path> [--repo <dir>] [--home <dir>] [--check|--dry-run]',
      )
      process.exit(0)
    } else {
      throw new Error(`unknown argument: ${arg}`)
    }
  }

  if (checkOnly && dryRun) {
    throw new Error('cannot combine --check and --dry-run')
  }

  const here = dirname(fileURLToPath(import.meta.url))
  const resolvedRepo = repoRoot ? resolve(repoRoot) : resolve(here, '..', '..')
  const resolvedManifest = manifestPath
    ? resolve(manifestPath)
    : resolve(resolvedRepo, 'scripts', 'settings.manifest.json')

  const entries = JSON.parse(readFileSync(resolvedManifest, 'utf8'))
  if (!Array.isArray(entries)) {
    throw new Error(`manifest ${resolvedManifest} must be a JSON array`)
  }

  const plans = entries.map((entry) => planEntry(entry, { repoRoot: resolvedRepo, homeDir }))

  let failed = false
  for (const p of plans) {
    const detail = p.drifts.length > 0 ? `: ${p.drifts.join(', ')}` : ''
    if (checkOnly) {
      if (p.status === 'ok') {
        console.log(`settings.config: OK ${p.name} (${p.targetPath})`)
      } else {
        console.log(`settings.config: DRIFT ${p.name} (${p.status}${detail})`)
        failed = true
      }
    } else if (dryRun) {
      if (p.status === 'ok') {
        console.log(`settings.config: [dry-run] OK ${p.name} (${p.targetPath})`)
      } else {
        console.log(`settings.config: [dry-run] would ${p.status} ${p.name} (${p.targetPath}${detail})`)
      }
    } else {
      if (p.status === 'ok') {
        console.log(`settings.config: OK ${p.name} (${p.targetPath})`)
      } else {
        applyPlan([p])
        console.log(`settings.config: APPLIED (${p.status}) ${p.name} -> ${p.targetPath}`)
      }
    }
  }

  if (checkOnly && failed) {
    console.log('  fix: scripts/settings.config.sh')
    process.exit(1)
  }
}

const isDirectRun =
  process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))

if (isDirectRun) {
  try {
    runCli(process.argv.slice(2))
  } catch (err) {
    console.error(`settings.config: ERROR: ${err.message}`)
    process.exit(1)
  }
}
