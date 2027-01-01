#!/usr/bin/env node
/**
 * Read-only health report for an Obsidian Markdown vault.
 *
 * Usage: node vault-health.mjs [--vault <dir>] [--json] [--help]
 * Default vault: $OBSIDIAN_VAULT_PATH, else ~/Obsidian/Zedros-Vault (macOS)
 * or ~/Documents/Zedros-Vault (Linux).
 * Exit status is 0 for a successful report; 1 for bad arguments or an unreadable vault.
 */
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { fileURLToPath } from 'node:url'

const SKIP_DIRS = new Set(['.git', '.obsidian'])
const SHORT_CHARS = 60
const DEFAULT_VAULT = process.env.OBSIDIAN_VAULT_PATH
  || path.join(os.homedir(), process.platform === 'darwin' ? 'Obsidian' : 'Documents', 'Zedros-Vault')

/** Recursively collect Markdown files with their vault-relative POSIX paths. */
function walkMarkdown(root) {
  const found = []
  const visit = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isDirectory()) {
        if (!SKIP_DIRS.has(entry.name)) visit(path.join(dir, entry.name))
      } else if (entry.isFile() && entry.name.toLowerCase().endsWith('.md')) {
        const abs = path.join(dir, entry.name)
        found.push({
          rel: path.relative(root, abs).split(path.sep).join('/'),
          text: fs.readFileSync(abs, 'utf8'),
        })
      }
    }
  }
  visit(root)
  found.sort((a, b) => a.rel.localeCompare(b.rel))
  return found
}

/** Return frontmatter presence, top-level keys, and aliases without a YAML dependency. */
function frontmatterInfo(text) {
  if (!text.startsWith('---\n')) return { present: false, keys: [], aliases: [] }
  const end = text.indexOf('\n---', 4)
  const block = end >= 0 ? text.slice(4, end) : text.slice(4)
  const lines = block.split('\n')
  const keys = []
  const aliases = []
  for (let i = 0; i < lines.length; i += 1) {
    const match = /^([A-Za-z_][A-Za-z0-9_ -]*):(.*)$/.exec(lines[i])
    if (!match) continue
    keys.push(match[1].trim())
    if (match[1].trim() !== 'aliases') continue
    const inline = match[2].trim()
    if (inline.startsWith('[') && inline.endsWith(']')) {
      for (const item of inline.slice(1, -1).split(',')) {
        const alias = item.trim().replace(/^['"]|['"]$/g, '')
        if (alias) aliases.push(alias)
      }
    } else {
      for (let j = i + 1; j < lines.length; j += 1) {
        const item = /^\s*-\s+(.+?)\s*$/.exec(lines[j])
        if (!item) break
        aliases.push(item[1].replace(/^['"]|['"]$/g, ''))
      }
    }
  }
  return { present: true, keys, aliases }
}

/** Extract wikilink targets, stripping aliases and heading anchors. */
function linkTargets(text) {
  const out = []
  for (const match of text.matchAll(/\[\[([^\[\]]+)\]\]/g)) {
    const target = match[1].split('|')[0].split('#')[0].trim()
    if (target) out.push(target)
  }
  return out
}

/** Compute deterministic vault metrics without modifying any file. */
export function analyzeVault(root) {
  const notes = walkMarkdown(root)
  const byPath = new Map()
  const byStem = new Map()
  const byAlias = new Map()
  const byBasename = new Map()
  const byTop = new Map()

  for (const note of notes) {
    const noExt = note.rel.replace(/\.md$/i, '')
    const lower = noExt.toLowerCase()
    const stem = path.posix.basename(lower)
    const base = path.posix.basename(note.rel)
    byPath.set(lower, note.rel)
    if (!byStem.has(stem)) byStem.set(stem, [])
    byStem.get(stem).push(note.rel)
    if (!byBasename.has(base)) byBasename.set(base, [])
    byBasename.get(base).push(note.rel)
    for (const alias of frontmatterInfo(note.text).aliases) {
      const key = alias.toLowerCase()
      if (!byAlias.has(key)) byAlias.set(key, [])
      byAlias.get(key).push(note.rel)
    }
    const top = note.rel.includes('/') ? note.rel.split('/')[0] : '(root)'
    byTop.set(top, (byTop.get(top) || 0) + 1)
  }

  const fmKeys = new Map()
  let frontmatter = 0
  let empty = 0
  let short = 0
  let noH1 = 0
  let markdownBytes = 0
  let notesWithLinks = 0
  let totalLinks = 0
  const inbound = new Map()
  const outbound = new Map()
  const broken = new Map()

  for (const note of notes) {
    const text = note.text
    markdownBytes += Buffer.byteLength(text, 'utf8')
    const trimmed = text.trim()
    if (!trimmed) empty += 1
    else if (trimmed.length < SHORT_CHARS) short += 1
    if (!/^# .+/m.test(text)) noH1 += 1

    const fm = frontmatterInfo(text)
    if (fm.present) {
      frontmatter += 1
      for (const key of fm.keys) fmKeys.set(key, (fmKeys.get(key) || 0) + 1)
    }

    const targets = linkTargets(text)
    if (targets.length) notesWithLinks += 1
    totalLinks += targets.length
    let outCount = 0
    for (const raw of new Set(targets.map((t) => t.toLowerCase()))) {
      const target = raw.replace(/\\/g, '/').replace(/^\.\//, '')
      const baseTarget = path.posix.basename(target)
      const resolved = byPath.has(target)
        ? [byPath.get(target)]
        : (byStem.get(baseTarget) || byAlias.get(target) || byAlias.get(baseTarget) || [])
      if (resolved.length) {
        outCount += 1
        for (const dest of resolved) {
          if (dest !== note.rel) inbound.set(dest, (inbound.get(dest) || 0) + 1)
        }
      } else {
        broken.set(raw, (broken.get(raw) || 0) + 1)
      }
    }
    outbound.set(note.rel, outCount)
  }

  const sortedCounts = (map, limit) =>
    [...map.entries()]
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .slice(0, limit)
      .map(([name, count]) => ({ name, count }))

  return {
    totalNotes: notes.length,
    markdownKiB: Math.round((markdownBytes / 1024) * 10) / 10,
    byTopFolder: sortedCounts(byTop, byTop.size),
    frontmatterNotes: frontmatter,
    frontmatterKeys: sortedCounts(fmKeys, 20),
    emptyNotes: empty,
    shortNotes: short,
    noH1Notes: noH1,
    duplicateBasenames: [...byBasename.entries()]
      .filter(([, paths]) => paths.length > 1)
      .sort((a, b) => a[0].localeCompare(b[0]))
      .map(([name, paths]) => ({ name, paths: paths.sort() })),
    notesWithLinks,
    totalLinks,
    unresolvedTargets: broken.size,
    unresolvedRefs: [...broken.values()].reduce((a, b) => a + b, 0),
    topUnresolved: sortedCounts(broken, 15),
    orphanNotes: notes.filter((n) => !inbound.has(n.rel)).length,
    noOutboundNotes: notes.filter((n) => !outbound.get(n.rel)).length,
    topHubs: sortedCounts(inbound, 15),
  }
}

/** Format the report for human reading. */
function formatReport(data) {
  const lines = [
    `notes: ${data.totalNotes} (${data.markdownKiB} KiB Markdown)`,
    `frontmatter: ${data.frontmatterNotes}/${data.totalNotes}`,
    `empty: ${data.emptyNotes}  short(<${SHORT_CHARS} chars): ${data.shortNotes}  no H1: ${data.noH1Notes}`,
    `notes with wikilinks: ${data.notesWithLinks}  total refs: ${data.totalLinks}`,
    `unresolved targets: ${data.unresolvedTargets} (${data.unresolvedRefs} refs)`,
    `orphans (no inbound): ${data.orphanNotes}  no outbound: ${data.noOutboundNotes}`,
    `duplicate basenames: ${data.duplicateBasenames.length}`,
    '',
    'Top folders:',
    ...data.byTopFolder.map((f) => `  ${String(f.count).padStart(5)}  ${f.name}`),
    '',
    'Frontmatter keys:',
    ...data.frontmatterKeys.map((k) => `  ${String(k.count).padStart(5)}  ${k.name}`),
    '',
    'Duplicate basenames:',
    ...data.duplicateBasenames.map((d) => `  ${d.name}: ${d.paths.join(', ')}`),
    '',
    'Top unresolved targets:',
    ...data.topUnresolved.map((u) => `  ${String(u.count).padStart(5)}  ${u.name}`),
    '',
    'Top hubs (inbound links):',
    ...data.topHubs.map((h) => `  ${String(h.count).padStart(5)}  ${h.name}`),
  ]
  return lines.join('\n')
}

function parseArgs(argv) {
  const opts = { vault: DEFAULT_VAULT, json: false, help: false }
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i]
    if (arg === '--help' || arg === '-h') opts.help = true
    else if (arg === '--json') opts.json = true
    else if (arg === '--vault') {
      const value = argv[++i]
      if (!value || value.startsWith('-')) throw new Error('--vault requires a directory')
      opts.vault = value.startsWith('~/') ? path.join(os.homedir(), value.slice(2)) : value
    } else throw new Error(`unknown argument: ${arg}`)
  }
  return opts
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const opts = parseArgs(process.argv.slice(2))
    if (opts.help) {
      console.log('Usage: node vault-health.mjs [--vault <dir>] [--json] [--help]')
    } else {
      const data = analyzeVault(opts.vault)
      console.log(opts.json ? JSON.stringify(data, null, 2) : formatReport(data))
    }
  } catch (err) {
    console.error(`vault-health: ${err.message}`)
    process.exitCode = 1
  }
}
