#!/usr/bin/env node
/**
 * Read OpenCode's local usage DB and persist per-project status, a dated log in
 * the Obsidian vault, and a global usage overview.
 *
 * Reads only whitelisted numeric/timestamp columns from `session_v2` joined to
 * `project.worktree`. Never reads prompt text, tool output, auth.json, or
 * service.json, and never writes to OpenCode's database.
 *
 * @module scripts.opencode.project-usage
 */
import { DatabaseSync } from 'node:sqlite'
import { createHash, randomBytes } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'

export const FILENAME = '.opencode-usage.md'
export const VAULT_FOLDER = path.join('Projects', 'token-usage')
export const INDEX_NOTE = 'Usage Index.md'
export const GLOBAL_NOTE = 'Global Usage.md'
export const SNAPSHOT_FILE = 'global-usage.json'
export const MACHINES_FOLDER = path.join(VAULT_FOLDER, '_machines')

const REQUIRED_COLUMNS = {
  session_v2: [
    'project_id', 'directory', 'model', 'agent', 'version', 'idle_outcome', 'cost',
    'tokens_input', 'tokens_output', 'tokens_reasoning',
    'tokens_cache_read', 'tokens_cache_write',
    'time_created', 'time_updated',
  ],
  project: ['id', 'worktree'],
}

const USAGE_QUERY = `
  SELECT
    COALESCE(p.worktree, s.directory) AS root,
    COUNT(*) AS sessions,
    COALESCE(SUM(s.cost), 0) AS cost,
    COALESCE(SUM(s.tokens_input), 0) AS input,
    COALESCE(SUM(s.tokens_output), 0) AS output,
    COALESCE(SUM(s.tokens_reasoning), 0) AS reasoning,
    COALESCE(SUM(s.tokens_cache_read), 0) AS cache_read,
    COALESCE(SUM(s.tokens_cache_write), 0) AS cache_write,
    MIN(s.time_created) AS first_activity,
    MAX(s.time_updated) AS last_activity
  FROM session_v2 s
  LEFT JOIN project p ON p.id = s.project_id
  GROUP BY root
  ORDER BY root
`

const MODEL_QUERY = `
  SELECT
    COALESCE(p.worktree, s.directory) AS root,
    s.model AS model,
    COUNT(*) AS sessions,
    COALESCE(SUM(s.cost), 0) AS cost,
    COALESCE(SUM(s.tokens_input), 0) AS input,
    COALESCE(SUM(s.tokens_output), 0) AS output,
    COALESCE(SUM(s.tokens_reasoning), 0) AS reasoning,
    COALESCE(SUM(s.tokens_cache_read), 0) AS cache_read,
    COALESCE(SUM(s.tokens_cache_write), 0) AS cache_write
  FROM session_v2 s
  LEFT JOIN project p ON p.id = s.project_id
  GROUP BY root, s.model
`

const BREAKDOWN_QUERY = `
  SELECT
    COALESCE(p.worktree, s.directory) AS root,
    COALESCE(s.agent, '(none)') AS agent,
    COALESCE(s.version, '(none)') AS version,
    COALESCE(s.idle_outcome, '(pending)') AS outcome,
    COUNT(*) AS sessions,
    COALESCE(SUM(s.cost), 0) AS cost,
    COALESCE(SUM(s.tokens_input + s.tokens_output + s.tokens_reasoning
        + s.tokens_cache_read + s.tokens_cache_write), 0) AS tokens,
    COALESCE(SUM(s.tokens_cache_read), 0) AS cache_read
  FROM session_v2 s
  LEFT JOIN project p ON p.id = s.project_id
  GROUP BY root, agent, version, outcome
`

const PROJECT_DAILY_QUERY = `
  SELECT
    COALESCE(p.worktree, s.directory) AS root,
    date(s.time_updated / 1000, 'unixepoch') AS day,
    COUNT(*) AS sessions,
    SUM(tokens_input + tokens_output + tokens_reasoning
        + tokens_cache_read + tokens_cache_write) AS tokens,
    COALESCE(SUM(cost), 0) AS cost
  FROM session_v2 s
  LEFT JOIN project p ON p.id = s.project_id
  GROUP BY root, day
  ORDER BY root, day DESC
`

const DAILY_QUERY = `
  SELECT
    date(time_updated / 1000, 'unixepoch') AS day,
    COUNT(*) AS sessions,
    SUM(tokens_input + tokens_output + tokens_reasoning
        + tokens_cache_read + tokens_cache_write) AS tokens,
    COALESCE(SUM(cost), 0) AS cost
  FROM session_v2
  GROUP BY day
  ORDER BY day DESC
  LIMIT 30
`

const HELP = `Usage: node scripts/opencode/project-usage.mjs <command> [options]

Commands:
  sync     Aggregate OpenCode usage and write status files + vault log
  show     Print the status file for a project (defaults to current directory)

Options:
  --db PATH        OpenCode SQLite DB (default: $OPENCODE_DB or XDG path)
  --vault PATH     Obsidian vault root (default: $OBSIDIAN_VAULT_PATH)
  --no-vault       Skip writing vault notes
  --root DIR       Restrict sync to projects inside DIR (repeatable)
  --dry-run        Report writes without changing any files
  --json           Emit JSON instead of Markdown / summary text
  --quiet          Suppress all output (for automatic refreshes)
  -h, --help       Show this help
`

function fail(message) {
  throw new Error(message)
}

// Manual thousands grouping avoids Node's ~8 ms ICU initialisation on startup.
const fmt = (n) => String(Math.trunc(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ',')
const isoDay = (iso) => iso.slice(0, 10)
const usd = (value) => value === 0
  ? '$0.00 (provider-reported; may be unpriced or subscription)'
  : `$${value < 0.01 ? value.toFixed(4) : value.toFixed(2)} (provider-reported)`

/** Resolve the OpenCode database path without invoking a PATH binary by default. */
export function defaultDbPath(env = process.env) {
  if (env.OPENCODE_DB) return env.OPENCODE_DB
  const dataHome = env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share')
  const standard = path.join(dataHome, 'opencode', 'opencode.db')
  if (fs.existsSync(standard)) return standard
  try {
    const output = execFileSync('opencode', ['debug', 'paths', 'db'], {
      encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000,
    }).trim()
    if (output) return output
  } catch {
    // Fall back to the standard XDG location.
  }
  return standard
}

/** Resolve the Obsidian vault path. */
export function defaultVaultPath(env = process.env) {
  return env.OBSIDIAN_VAULT_PATH
    || path.join(os.homedir(), process.platform === 'darwin' ? 'Obsidian' : 'Documents', 'Zedros-Vault')
}

/**
 * Fingerprint only safe OpenCode config files (never credentials or DBs).
 * Stores hashes, not contents, so future audits can compare token efficiency
 * across configuration changes without leaking config secrets.
 */
export function configFingerprint(env = process.env) {
  const home = os.homedir()
  const configDir = env.XDG_CONFIG_HOME || path.join(home, '.config')
  const oc = path.join(configDir, 'opencode')
  const dotfiles = env.DOTFILES || path.join(home, '.dotfiles')
  const candidates = [
    path.join(oc, 'opencode.json'),
    path.join(oc, 'cli.json'),
    path.join(oc, 'tui.json'),
    path.join(oc, 'tui.jsonc'),
    path.join(dotfiles, 'opencode', 'opencode.json'),
    path.join(home, '.config', 'opencode', 'opencode.json'),
  ]
  try {
    candidates.push(...fs.globSync('*.{js,mjs,json}', { cwd: oc, absolute: true }))
    candidates.push(...fs.globSync('herdr-*', { cwd: configDir, absolute: true, nodir: true }))
  } catch {
    // Older Node without globSync: core config files are still hashed.
  }
  const seen = new Set()
  const entries = []
  for (const file of candidates) {
    let canonical
    try { canonical = fs.realpathSync(file) } catch { continue }
    if (seen.has(canonical)) continue
    if (!readRegularFile(canonical, 'config file')) continue
    seen.add(canonical)
    const digest = createHash('sha256').update(fs.readFileSync(canonical)).digest('hex').slice(0, 16)
    entries.push(`${canonical.replace(`${home}/`, '~/')}:${digest}`)
  }
  entries.sort()
  const signature = createHash('sha256').update(entries.join('\n')).digest('hex').slice(0, 16)
  return { signature, files: entries.map((e) => e.split(':')[0]) }
}

/** Aggregate per-(root, model) rows into global model totals. */
export function aggregateModels(rows) {
  const map = new Map()
  for (const row of rows) {
    const acc = map.get(row.model) || {
      model: row.model, sessions: 0, cost_usd: 0,
      tokens: { input: 0, output: 0, reasoning: 0, cache_read: 0, cache_write: 0, total: 0 },
    }
    acc.sessions += row.sessions
    acc.cost_usd += row.cost_usd
    for (const key of Object.keys(acc.tokens)) acc.tokens[key] += row.tokens[key]
    map.set(row.model, acc)
  }
  return [...map.values()].map((r) => ({ ...r, cost_usd: Number(r.cost_usd.toFixed(6)) }))
    .sort((a, b) => b.tokens.total - a.tokens.total)
}

/** Aggregate breakdown rows by agent, version or outcome. */
export function aggregateBreakdown(rows, key) {
  const map = new Map()
  for (const row of rows) {
    const acc = map.get(row[key]) || { name: row[key], sessions: 0, tokens: 0, cost_usd: 0 }
    acc.sessions += row.sessions
    acc.tokens += row.tokens
    acc.cost_usd += row.cost_usd
    map.set(row[key], acc)
  }
  return [...map.values()].map((r) => ({ ...r, cost_usd: Number(r.cost_usd.toFixed(6)) }))
    .sort((a, b) => b.tokens - a.tokens)
}

/** Token-efficiency ratios that make config changes comparable over time. */
export function efficiency(projects) {
  const sessions = projects.reduce((a, p) => a + p.sessions, 0)
  const tokens = projects.reduce((a, p) => a + p.tokens.total, 0)
  const nonCached = projects.reduce((a, p) => a + p.tokens.input, 0)
  const output = projects.reduce((a, p) => a + p.tokens.output, 0)
  const cacheRead = projects.reduce((a, p) => a + p.tokens.cache_read, 0)
  const cacheWrite = projects.reduce((a, p) => a + p.tokens.cache_write, 0)
  const cost = Number(projects.reduce((a, p) => a + p.cost_usd, 0).toFixed(6))
  const cacheTotal = nonCached + cacheRead + cacheWrite
  return {
    sessions,
    tokens,
    cost_usd: cost,
    tokens_per_session: sessions ? Math.round(tokens / sessions) : 0,
    output_per_session: sessions ? Math.round(output / sessions) : 0,
    cache_read_ratio: cacheTotal ? Number((cacheRead / cacheTotal).toFixed(4)) : 0,
    cost_per_session: sessions ? Number((cost / sessions).toFixed(6)) : 0,
  }
}

/** Fail loudly when OpenCode's internal schema no longer matches expectations. */
export function verifySchema(db) {
  for (const [table, columns] of Object.entries(REQUIRED_COLUMNS)) {
    const found = new Set(db.prepare(`PRAGMA table_info(${table})`).all().map((c) => c.name))
    const missing = columns.filter((c) => !found.has(c))
    if (missing.length > 0) {
      fail(`Unsupported OpenCode schema: ${table} missing ${missing.join(', ')}`)
    }
  }
}

/** Return one plain-object aggregate per project root. */
export function collectProjects(db) {
  verifySchema(db)
  return db.prepare(USAGE_QUERY).all().map((row) => {
    const tokens = {
      input: Number(row.input),
      output: Number(row.output),
      reasoning: Number(row.reasoning),
      cache_read: Number(row.cache_read),
      cache_write: Number(row.cache_write),
    }
    return {
      root: path.resolve(String(row.root)),
      sessions: Number(row.sessions),
      tokens: { ...tokens, total: Object.values(tokens).reduce((a, b) => a + b, 0) },
      cost_usd: Number(Number(row.cost).toFixed(6)),
      first_activity: new Date(Number(row.first_activity)).toISOString(),
      last_activity: new Date(Number(row.last_activity)).toISOString(),
    }
  })
}

/** Return per-project, per-model token/cost aggregates from session_v2.model. */
export function collectModelUsage(db) {
  return db.prepare(MODEL_QUERY).all().map((row) => {
    let label = 'unknown'
    try {
      const m = JSON.parse(String(row.model || ''))
      if (m && m.id) {
        label = `${m.providerID || 'unknown'}/${m.id}${m.variant ? ` (${m.variant})` : ''}`
      }
    } catch {
      // Null or non-JSON model stays 'unknown'.
    }
    const tokens = {
      input: Number(row.input),
      output: Number(row.output),
      reasoning: Number(row.reasoning),
      cache_read: Number(row.cache_read),
      cache_write: Number(row.cache_write),
    }
    return {
      root: path.resolve(String(row.root)),
      model: label,
      sessions: Number(row.sessions),
      cost_usd: Number(row.cost),
      tokens: { ...tokens, total: Object.values(tokens).reduce((a, b) => a + b, 0) },
    }
  })
}

/** Return per-project, per-agent/version/outcome aggregates from session_v2. */
export function collectBreakdown(db) {
  return db.prepare(BREAKDOWN_QUERY).all().map((row) => ({
    root: path.resolve(String(row.root)),
    agent: String(row.agent),
    version: String(row.version),
    outcome: String(row.outcome),
    sessions: Number(row.sessions),
    cost_usd: Number(row.cost),
    tokens: Number(row.tokens),
    cache_read: Number(row.cache_read),
  }))
}

/** Return per-project daily activity (UTC, by session last activity). */
export function collectProjectDaily(db) {
  return db.prepare(PROJECT_DAILY_QUERY).all().map((row) => ({
    root: path.resolve(String(row.root)),
    day: String(row.day),
    sessions: Number(row.sessions),
    tokens: Number(row.tokens),
    cost_usd: Number(Number(row.cost).toFixed(6)),
  }))
}

/** Return up to 30 days of session activity (UTC, by session last activity). */
export function collectDailyActivity(db) {
  return db.prepare(DAILY_QUERY).all().map((row) => ({
    day: String(row.day),
    sessions: Number(row.sessions),
    tokens: Number(row.tokens),
    cost_usd: Number(Number(row.cost).toFixed(6)),
  }))
}

/** Deterministic signature of a project's aggregate numbers. */
function signature(project) {
  const payload = JSON.stringify({
    sessions: project.sessions, tokens: project.tokens, cost_usd: project.cost_usd,
  })
  return createHash('sha256').update(payload).digest('hex').slice(0, 16)
}

const pct = (part, whole) => whole ? `${((part / whole) * 100).toFixed(1)}%` : '0.0%'

function tokenTable(tokens, withPercent = false) {
  const header = withPercent ? '| Counter | Tokens | % of total |' : '| Counter | Tokens |'
  const divider = withPercent ? '| --- | ---: | ---: |' : '| --- | ---: |'
  const rows = [
    ['Input (non-cached)', tokens.input],
    ['Output', tokens.output],
    ['Reasoning', tokens.reasoning],
    ['Cache read', tokens.cache_read],
    ['Cache write', tokens.cache_write],
  ]
  return `${header}\n${divider}\n${rows.map(([name, value]) => withPercent
    ? `| ${name} | ${fmt(value)} | ${pct(value, tokens.total)} |`
    : `| ${name} | ${fmt(value)} |`).join('\n')}\n| **Total** | **${fmt(tokens.total)}** |${withPercent ? ' **100.0%** |' : ''}`
}

/** Build the per-project statistics used by both the repo file and vault note. */
export function projectStats(root, modelRows, breakdownRows, dailyRows) {
  const scoped = (list) => list.filter((r) => r.root === root)
  const breakdown = scoped(breakdownRows)
  return {
    models: aggregateModels(scoped(modelRows)),
    agents: aggregateBreakdown(breakdown, 'agent'),
    versions: aggregateBreakdown(breakdown, 'version'),
    outcomes: aggregateBreakdown(breakdown, 'outcome'),
    daily: scoped(dailyRows).slice(0, 30),
  }
}

const emptyRow = (cols) => `| _none_ |${' |'.repeat(cols - 1)}`

/** Shared report body: identical statistics in repo files and vault notes. */
export function renderProjectBody(project, stats, config, machineCount = 1) {
  const display = path.basename(project.root)
  const eff = efficiency([project])
  const total = project.tokens.total
  return `# ${display} — OpenCode usage

${project.sessions} ${project.sessions === 1 ? 'session' : 'sessions'} · ${stats.models.length} models · ${machineCount} ${machineCount === 1 ? 'machine' : 'machines'} · ${usd(project.cost_usd)} · first ${isoDay(project.first_activity)} · last ${isoDay(project.last_activity)}

${tokenTable(project.tokens, true)}

## Efficiency

- Tokens per session: **${fmt(eff.tokens_per_session)}**
- Output tokens per session: **${fmt(eff.output_per_session)}**
- Cache read share: **${(eff.cache_read_ratio * 100).toFixed(1)}%**
- Recorded cost per session: **$${eff.cost_per_session.toFixed(6)}**
- Active config fingerprint (this machine): \`${config.signature}\`

## Models used

Attributed by each session's recorded model; variants shown separately. Percentages are of this project's totals.

| Model | Sessions | % sessions | Tokens | % tokens | Cache read % | Cost |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
${stats.models.length ? stats.models.map((m) => `| ${m.model} | ${m.sessions} | ${pct(m.sessions, eff.sessions)} | ${fmt(m.tokens.total)} | ${pct(m.tokens.total, total)} | ${pct(m.tokens.cache_read, m.tokens.input + m.tokens.cache_read + m.tokens.cache_write)} | $${m.cost_usd.toFixed(4)} |`).join('\n') : emptyRow(7)}

## Agents

| Agent | Sessions | % sessions | Tokens | % tokens | Cost |
| --- | ---: | ---: | ---: | ---: | ---: |
${stats.agents.length ? stats.agents.map((a) => `| ${a.name} | ${a.sessions} | ${pct(a.sessions, eff.sessions)} | ${fmt(a.tokens)} | ${pct(a.tokens, total)} | $${a.cost_usd.toFixed(4)} |`).join('\n') : emptyRow(6)}

## Outcomes

| Outcome | Sessions | % sessions | Tokens | % tokens |
| --- | ---: | ---: | ---: | ---: |
${stats.outcomes.length ? stats.outcomes.map((o) => `| ${o.name} | ${o.sessions} | ${pct(o.sessions, eff.sessions)} | ${fmt(o.tokens)} | ${pct(o.tokens, total)} |`).join('\n') : emptyRow(5)}

## OpenCode versions

| Version | Sessions | % sessions | Tokens | % tokens |
| --- | ---: | ---: | ---: | ---: |
${stats.versions.length ? stats.versions.map((v) => `| ${v.name} | ${v.sessions} | ${pct(v.sessions, eff.sessions)} | ${fmt(v.tokens)} | ${pct(v.tokens, total)} |`).join('\n') : emptyRow(5)}

## Daily activity (UTC, by session last activity)

| Date | Sessions | Tokens | Cost |
| --- | ---: | ---: | ---: |
${stats.daily.length ? stats.daily.map((d) => `| ${d.day} | ${d.sessions} | ${fmt(d.tokens)} | $${d.cost_usd.toFixed(4)} |`).join('\n') : emptyRow(4)}
`
}

/** Render the deterministic, idempotent project status file. */
export function renderUsageFile(project, stats, config, machineCount = 1) {
  return `---
type: project-usage
machines: ${machineCount}
config_signature: ${config.signature}
sessions: ${project.sessions}
tokens:
  input: ${project.tokens.input}
  output: ${project.tokens.output}
  reasoning: ${project.tokens.reasoning}
  cache_read: ${project.tokens.cache_read}
  cache_write: ${project.tokens.cache_write}
  total: ${project.tokens.total}
cost_usd: ${project.cost_usd}
first_activity: ${project.first_activity}
last_activity: ${project.last_activity}
---
${renderProjectBody(project, stats, config, machineCount)}`
}

/** Parse the generated frontmatter block (no external YAML dependency). */
export function parseUsageFile(content) {
  const match = /^---\n([\s\S]*?)\n---\n/.exec(content)
  if (!match) fail('Status file has no YAML frontmatter')
  const data = { tokens: {} }
  let inTokens = false
  for (const line of match[1].split('\n')) {
    const nested = /^ {2}([a-z_]+): (.+)$/.exec(line)
    if (inTokens && nested) {
      data.tokens[nested[1]] = Number(nested[2])
      continue
    }
    const top = /^([a-z_]+):(?: (.+))?$/.exec(line)
    if (!top) fail(`Unexpected frontmatter line: ${line}`)
    inTokens = top[1] === 'tokens'
    if (inTokens || !top[2]) continue
    data[top[1]] = ['sessions', 'cost_usd'].includes(top[1]) ? Number(top[2]) : top[2]
  }
  return data
}

/** Reject symlinks on a path component before reading or writing through it. */
function assertNotSymlink(target, label) {
  const stat = fs.lstatSync(target, { throwIfNoEntry: false })
  if (stat && stat.isSymbolicLink()) fail(`Refusing symbolic link for ${label}: ${target}`)
  return stat
}

/** Atomically create a file with O_EXCL | O_NOFOLLOW, then rename into place. */
export function writeAtomic(target, content, mode = 0o600) {
  const tmp = `${target}.tmp-${randomBytes(8).toString('hex')}`
  const flags = fs.constants.O_WRONLY | fs.constants.O_CREAT
    | fs.constants.O_EXCL | fs.constants.O_NOFOLLOW
  const fd = fs.openSync(tmp, flags, mode)
  try {
    fs.writeFileSync(fd, content)
  } finally {
    fs.closeSync(fd)
  }
  try {
    fs.renameSync(tmp, target)
  } catch (error) {
    try { fs.unlinkSync(tmp) } catch { /* already gone */ }
    throw error
  }
}

/** Read a regular file, refusing symlinks, FIFOs and devices. */
function readRegularFile(target, label) {
  const stat = assertNotSymlink(target, label)
  if (!stat || !stat.isFile()) return null
  return fs.readFileSync(target, 'utf8')
}

/** Resolve a repo's local git exclude file, validating .git and gitdir pointers. */
export function resolveExcludePath(root) {
  const dotGit = path.join(root, '.git')
  const dotGitStat = assertNotSymlink(dotGit, '.git')
  if (!dotGitStat) return null
  let gitdir = dotGit
  if (dotGitStat.isFile()) {
    const pointer = /^gitdir: (.+)$/.exec(fs.readFileSync(dotGit, 'utf8').trim())
    if (!pointer) return null
    gitdir = path.resolve(root, pointer[1])
    assertNotSymlink(gitdir, 'gitdir')
    const canonical = fs.realpathSync(gitdir)
    // Worktree gitdirs live under a parent repository's .git/worktrees/.
    if (!canonical.includes(`${path.sep}.git${path.sep}`)) {
      fail(`Refusing gitdir outside a repository: ${canonical}`)
    }
    gitdir = canonical
  }
  const info = path.join(gitdir, 'info')
  const infoStat = assertNotSymlink(info, 'git/info')
  if (infoStat && !infoStat.isDirectory()) return null
  const exclude = path.join(info, 'exclude')
  assertNotSymlink(exclude, 'git/info/exclude')
  return exclude
}

/** Add local-only ignore patterns to a repo's .git/info/exclude. */
export function ensureIgnored(root) {
  const exclude = resolveExcludePath(root)
  if (!exclude) return false
  fs.mkdirSync(path.dirname(exclude), { recursive: true })
  const existing = readRegularFile(exclude, 'git/info/exclude') || ''
  const lines = existing.split('\n')
  const patterns = [FILENAME, `${FILENAME}.tmp-*`]
  const addition = patterns.filter((p) => !lines.includes(p))
  if (addition.length === 0) return false
  const prefix = existing && !existing.endsWith('\n') ? '\n' : ''
  const fd = fs.openSync(exclude,
    fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_APPEND | fs.constants.O_NOFOLLOW,
    0o600)
  try {
    fs.writeFileSync(fd, prefix + addition.map((p) => `${p}\n`).join(''))
  } finally {
    fs.closeSync(fd)
  }
  return true
}

/** Deterministic, collision-free vault note slug for a project root. */
export function slugFor(root, used = new Set()) {
  const base = path.basename(root).replace(/[^A-Za-z0-9._-]+/g, '-').replace(/^[.-]+|[.-]+$/g, '') || 'project'
  const hash = createHash('sha256').update(root).digest('hex').slice(0, 6)
  let slug = `usage-${base}`
  if (used.has(slug)) slug = `${slug}-${hash}`
  used.add(slug)
  return slug
}

function frontmatterField(content, key) {
  const match = new RegExp(`^${key}: (.+)$`, 'm').exec(content)
  return match ? match[1] : null
}

/** Render a per-project vault note from merged stats and merged history. */
export function renderProjectNote(project, slug, folder, config, stats, history, machineCount = 1, now = new Date()) {
  const display = path.basename(project.root)
  const date = now.toISOString().slice(0, 10)
  const existing = readRegularFile(path.join(folder, `${slug}.md`), 'vault note')
  const created = (existing && frontmatterField(existing, 'created')) || date
  return `---
id: ${slug}
aliases:
  - "${display} usage"
tags:
  - opencode
  - token-usage
type: project-note
status: seed
created: ${created}
updated: ${date}
path: ${project.root}
machines: ${machineCount}
sessions: ${project.sessions}
tokens:
  input: ${project.tokens.input}
  output: ${project.tokens.output}
  reasoning: ${project.tokens.reasoning}
  cache_read: ${project.tokens.cache_read}
  cache_write: ${project.tokens.cache_write}
  total: ${project.tokens.total}
cost_usd: ${project.cost_usd}
first_activity: ${project.first_activity}
last_activity: ${project.last_activity}
---
${renderProjectBody(project, stats, config, machineCount)}
## Log

${renderHistory(history)}
`
}

/** Render the global overview note with overall totals and daily activity. */
export function renderGlobalNote(projects, daily, slugs, config, models, breakdown, configAudit, machineCount = 1, now = new Date()) {
  const date = now.toISOString().slice(0, 10)
  const tokens = {
    input: projects.reduce((a, p) => a + p.tokens.input, 0),
    output: projects.reduce((a, p) => a + p.tokens.output, 0),
    reasoning: projects.reduce((a, p) => a + p.tokens.reasoning, 0),
    cache_read: projects.reduce((a, p) => a + p.tokens.cache_read, 0),
    cache_write: projects.reduce((a, p) => a + p.tokens.cache_write, 0),
  }
  tokens.total = Object.values(tokens).reduce((a, b) => a + b, 0)
  const eff = efficiency(projects)
  const first = projects.reduce((a, p) => (a && a < p.first_activity ? a : p.first_activity), '')
  const last = projects.reduce((a, p) => (a && a > p.last_activity ? a : p.last_activity), '')
  const slugByRoot = new Map(projects.map((p, i) => [p.root, slugs[i]]))
  const top = [...projects].sort((a, b) => b.tokens.total - a.tokens.total).slice(0, 10)
  return `---
id: token-usage-global
aliases:
  - Global Token Usage
tags:
  - opencode
  - token-usage
type: note
status: seed
created: ${date}
updated: ${date}
projects: ${projects.length}
machines: ${machineCount}
sessions: ${eff.sessions}
models_used: ${models.length}
config_signature: ${config.signature}
tokens_per_session: ${eff.tokens_per_session}
output_per_session: ${eff.output_per_session}
cache_read_ratio: ${eff.cache_read_ratio}
cost_per_session: ${eff.cost_per_session}
tokens:
  input: ${tokens.input}
  output: ${tokens.output}
  reasoning: ${tokens.reasoning}
  cache_read: ${tokens.cache_read}
  cache_write: ${tokens.cache_write}
  total: ${tokens.total}
cost_usd: ${eff.cost_usd}
first_activity: ${first}
last_activity: ${last}
---
# Global OpenCode usage

All ${projects.length} projects combined across ${machineCount} ${machineCount === 1 ? 'machine' : 'machines'} · ${eff.sessions} sessions · ${models.length} models · ${usd(eff.cost_usd)} · first ${isoDay(first)} · last ${isoDay(last)}

${tokenTable(tokens, true)}

## Models used

Attributed by each session's recorded model; variants shown separately. Percentages are of the totals above.

| Model | Sessions | % sessions | Tokens | % tokens | Cache read % | Cost |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
${models.map((m) => `| ${m.model} | ${m.sessions} | ${pct(m.sessions, eff.sessions)} | ${fmt(m.tokens.total)} | ${pct(m.tokens.total, tokens.total)} | ${pct(m.tokens.cache_read, m.tokens.input + m.tokens.cache_read + m.tokens.cache_write)} | $${m.cost_usd.toFixed(4)} |`).join('\n')}

## Agents

| Agent | Sessions | % sessions | Tokens | % tokens | Cost |
| --- | ---: | ---: | ---: | ---: | ---: |
${breakdown.agents.map((a) => `| ${a.name} | ${a.sessions} | ${pct(a.sessions, eff.sessions)} | ${fmt(a.tokens)} | ${pct(a.tokens, tokens.total)} | $${a.cost_usd.toFixed(4)} |`).join('\n')}

## OpenCode versions

| Version | Sessions | % sessions | Tokens | % tokens |
| --- | ---: | ---: | ---: | ---: |
${breakdown.versions.map((v) => `| ${v.name} | ${v.sessions} | ${pct(v.sessions, eff.sessions)} | ${fmt(v.tokens)} | ${pct(v.tokens, tokens.total)} |`).join('\n')}

## Outcomes

| Outcome | Sessions | % sessions | Tokens | % tokens |
| --- | ---: | ---: | ---: | ---: |
${breakdown.outcomes.map((o) => `| ${o.name} | ${o.sessions} | ${pct(o.sessions, eff.sessions)} | ${fmt(o.tokens)} | ${pct(o.tokens, tokens.total)} |`).join('\n')}

## Efficiency

- Tokens per session: **${fmt(eff.tokens_per_session)}**
- Output tokens per session: **${fmt(eff.output_per_session)}**
- Cache read share: **${(eff.cache_read_ratio * 100).toFixed(1)}%** (cache read / non-cached input + cache read + cache write)
- Recorded cost per session: **$${eff.cost_per_session.toFixed(6)}**
- Active config fingerprint (this machine): \`${config.signature}\` (SHA-256 of safe config file hashes; no secrets stored)

## Top projects

| Project | Sessions | Tokens | Cost |
| --- | ---: | ---: | ---: |
${top.map((p) => `| [[${slugByRoot.get(p.root)}]] | ${p.sessions} | ${fmt(p.tokens.total)} | $${p.cost_usd.toFixed(4)} |`).join('\n')}

## Daily activity (UTC, by session last activity)

| Date | Sessions | Tokens | Cost |
| --- | ---: | ---: | ---: |
${daily.map((d) => `| ${d.day} | ${d.sessions} | ${fmt(d.tokens)} | $${d.cost_usd.toFixed(4)} |`).join('\n')}

## Config audit log

One row per machine and configuration fingerprint. Compare tokens/session and cache share across configs; cumulative totals at each row can be differenced for per-config usage.

| Date | Machine | Config | Sessions | Tokens/session | Cache read % | Cost |
| --- | --- | --- | ---: | ---: | ---: | ---: |
${configAudit.map((r) => `| ${String(r.timestamp || '').slice(0, 10)} | ${r.machine_id} | ${r.config_signature} | ${r.sessions} | ${fmt(r.tokens_per_session)} | ${r.cache_read_pct} | $${r.cost_usd.toFixed(4)} |`).join('\n')}
`
}

/** Render the vault index linking all project notes and the global overview. */
export function renderIndexNote(projects, slugs, machineCount = 1, now = new Date()) {
  const date = now.toISOString().slice(0, 10)
  const total = projects.reduce((a, p) => a + p.tokens.total, 0)
  const sessions = projects.reduce((a, p) => a + p.sessions, 0)
  return `---
id: token-usage-index
aliases:
  - Token Usage Index
tags:
  - opencode
  - token-usage
type: index
status: seed
created: ${date}
updated: ${date}
---
# OpenCode usage index

Overall stats: [[Global Usage]] · ${machineCount} ${machineCount === 1 ? 'machine' : 'machines'} · ${projects.length} projects · ${sessions} sessions · ${fmt(total)} tokens

| Project | Sessions | Tokens | Cost | Last activity |
| --- | ---: | ---: | ---: | --- |
${projects.map((p, i) => `| [[${slugs[i]}]] | ${p.sessions} | ${fmt(p.tokens.total)} | $${p.cost_usd.toFixed(4)} | ${isoDay(p.last_activity)} |`).join('\n')}
`
}

/** Stable per-machine identifier, kept outside the vault so it survives renames. */
export function machineId(env = process.env) {
  if (env.PU_MACHINE_ID) return env.PU_MACHINE_ID.replace(/[^A-Za-z0-9._-]+/g, '-') || 'machine'
  const dir = path.join(env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'opencode-usage')
  const file = path.join(dir, 'machine-id')
  const existing = readRegularFile(file, 'machine-id')
  if (existing && existing.trim()) return existing.trim()
  const id = randomBytes(16).toString('hex')
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 })
  writeAtomic(file, `${id}\n`, 0o600)
  return id
}

/** Read all machine snapshots from the vault, ignoring Syncthing conflict files. */
export function readSnapshots(vaultPath) {
  const dir = path.join(vaultPath, MACHINES_FOLDER)
  if (!fs.existsSync(dir)) return []
  const snapshots = []
  for (const name of fs.readdirSync(dir)) {
    if (!name.endsWith('.json') || name.includes('.sync-conflict-') || name.startsWith('.stfolder')) continue
    const content = readRegularFile(path.join(dir, name), 'machine snapshot')
    if (!content) continue
    try {
      snapshots.push(JSON.parse(content))
    } catch {
      console.error(`project-usage: ignoring unreadable snapshot ${name}`)
    }
  }
  return snapshots
}

const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0)

/** Merge numeric aggregates from all machines (sessions are disjoint by machine). */
export function mergeSnapshots(snapshots) {
  const projects = new Map()
  const daily = new Map()
  const modelRows = []
  const breakdownRows = []
  const projectDaily = []
  const history = []
  const configAudit = []
  for (const snap of snapshots) {
    const mid = snap.machine_id || 'unknown'
    for (const p of snap.projects || []) {
      const acc = projects.get(p.root) || {
        root: p.root, sessions: 0, cost_usd: 0,
        tokens: { input: 0, output: 0, reasoning: 0, cache_read: 0, cache_write: 0, total: 0 },
        first_activity: p.first_activity, last_activity: p.last_activity,
      }
      acc.sessions += p.sessions
      acc.cost_usd += p.cost_usd
      for (const key of Object.keys(acc.tokens)) acc.tokens[key] += Number(p.tokens?.[key] || 0)
      if (p.first_activity && (!acc.first_activity || p.first_activity < acc.first_activity)) acc.first_activity = p.first_activity
      if (p.last_activity && (!acc.last_activity || p.last_activity > acc.last_activity)) acc.last_activity = p.last_activity
      projects.set(p.root, acc)
    }
    for (const d of snap.daily || []) {
      const acc = daily.get(d.day) || { day: d.day, sessions: 0, tokens: 0, cost_usd: 0 }
      acc.sessions += d.sessions
      acc.tokens += d.tokens
      acc.cost_usd += d.cost_usd
      daily.set(d.day, acc)
    }
    modelRows.push(...(snap.modelRows || []))
    breakdownRows.push(...(snap.breakdownRows || []))
    projectDaily.push(...(snap.projectDaily || []))
    history.push(...(snap.history || []).map((h) => ({ ...h, machine_id: h.machine_id || mid })))
    configAudit.push(...(snap.config_audit || []).map((r) => ({ ...r, machine_id: r.machine_id || mid })))
  }
  const mergedProjects = [...projects.values()].map((p) => ({
    ...p, cost_usd: Number(p.cost_usd.toFixed(6)),
  })).sort((a, b) => byText(a.root, b.root))
  history.sort((a, b) => byText(String(a.timestamp), String(b.timestamp)))
  configAudit.sort((a, b) => byText(String(a.timestamp), String(b.timestamp)))
  return {
    projects: mergedProjects,
    daily: [...daily.values()].sort((a, b) => byText(b.day, a.day)).slice(0, 30),
    modelRows,
    breakdownRows,
    projectDaily,
    history,
    configAudit,
    machines: snapshots.length,
  }
}

/** Convert dated bullets from legacy per-project vault notes into history entries. */
export function migrateLegacyHistory(folder) {
  if (!fs.existsSync(folder)) return []
  const entries = []
  for (const name of fs.readdirSync(folder)) {
    if (!name.startsWith('usage-') || !name.endsWith('.md')) continue
    const content = readRegularFile(path.join(folder, name), 'vault note')
    if (!content) continue
    const pathMatch = /^path: (.+)$/m.exec(content)
    const logMatch = /## Log\n([\s\S]*?)(?:\n<!-- signature: [0-9a-f]+ -->\s*)?$/.exec(content)
    if (!pathMatch || !logMatch) continue
    let day = ''
    for (const line of logMatch[1].split('\n')) {
      const heading = /^### (\d{4}-\d{2}-\d{2})$/.exec(line.trim())
      if (heading) { day = heading[1]; continue }
      const bullet = /^- (\d{2}:\d{2}) · (.+)$/.exec(line.trim())
      if (bullet && day) {
        entries.push({
          timestamp: `${day}T${bullet[1]}:00Z`,
          root: path.resolve(pathMatch[1]),
          machine_id: 'legacy',
          config_signature: '',
          text: `${bullet[2]} · legacy`,
        })
      }
    }
  }
  return entries.sort((a, b) => byText(a.timestamp, b.timestamp))
}

/** Render a merged, chronological project history without per-note appends. */
export function renderHistory(entries) {
  const days = new Map()
  for (const entry of entries) {
    const day = String(entry.timestamp || '').slice(0, 10)
    const text = String(entry.text || '').replace(/^- /, '')
    if (!days.has(day)) days.set(day, [])
    days.get(day).push(`- ${text}`)
  }
  return [...days.entries()]
    .sort((a, b) => byText(a[0], b[0]))
    .map(([day, lines]) => `### ${day}\n${lines.join('\n')}`)
    .join('\n\n')
}

function isRootAllowed(root, roots) {
  if (roots.length === 0) return true
  return roots.some((allowed) => root === allowed || root.startsWith(`${allowed}${path.sep}`))
}

/** Aggregate locally, merge machine snapshots, and render status + vault notes. */
export function sync({ dbPath, vaultPath, noVault = false, roots = [], dryRun = false, out = () => {}, now = new Date(), env = process.env }) {
  if (!fs.existsSync(dbPath)) fail(`OpenCode database not found: ${dbPath}`)
  const db = new DatabaseSync(dbPath, { readOnly: true, timeout: 5000 })
  let projects, daily, modelRows, breakdownRows, projectDaily
  try {
    projects = collectProjects(db)
    daily = collectDailyActivity(db)
    modelRows = collectModelUsage(db)
    breakdownRows = collectBreakdown(db)
    projectDaily = collectProjectDaily(db)
  } finally {
    db.close()
  }

  const canonical = (target) => {
    try { return fs.realpathSync(target) } catch { return null }
  }
  const canonicalize = (rows) => rows
    .map((row) => ({ ...row, root: canonical(row.root) }))
    .filter((row) => row.root !== null)
  const canonicalRoots = roots.map((r) => fs.realpathSync(r))
  const localProjects = projects.map((p) => ({ ...p, root: canonical(p.root) })).filter((p) => p.root !== null)
  const localModels = canonicalize(modelRows)
  const localBreakdown = canonicalize(breakdownRows)
  const localProjectDaily = canonicalize(projectDaily)
  const config = configFingerprint(env)
  const id = machineId(env)
  const useVault = !noVault && vaultPath && fs.existsSync(vaultPath)
    && assertNotSymlink(vaultPath, 'vault')?.isDirectory()
  const result = {
    total: 0, written: 0, unchanged: 0, skipped: 0,
    vaultWritten: 0, vaultUnchanged: 0, config_signature: config.signature,
    machine_id: id, dryRun,
  }
  let merged
  if (useVault) {
    const folder = path.join(vaultPath, VAULT_FOLDER)
    const machinesDir = path.join(vaultPath, MACHINES_FOLDER)
    const existing = readSnapshots(vaultPath)
    const prev = existing.find((s) => s.machine_id === id)
    const localRoots = new Set(localProjects.map((p) => p.root))
    const history = prev?.history ? [...prev.history]
      : migrateLegacyHistory(folder).filter((h) => localRoots.has(h.root))
    const time = now.toISOString().slice(11, 16)
    for (const project of localProjects) {
      const sig = signature(project)
      const last = history.filter((h) => h.machine_id === id && h.root === project.root).at(-1)
      if (!last || last.signature !== sig) {
        history.push({
          timestamp: now.toISOString(), root: project.root, machine_id: id,
          config_signature: config.signature, signature: sig,
          text: `${time} · ${project.sessions} ${project.sessions === 1 ? 'session' : 'sessions'} · ${fmt(project.tokens.total)} tokens · ${usd(project.cost_usd)} · cfg ${config.signature.slice(0, 8)} · ${id}`,
        })
      }
    }
    const configAudit = prev?.config_audit ? [...prev.config_audit] : []
    const localEff = efficiency(localProjects.filter((p) => isRootAllowed(p.root, canonicalRoots)))
    if (configAudit.at(-1)?.config_signature !== config.signature) {
      configAudit.push({
        timestamp: now.toISOString(), config_signature: config.signature,
        sessions: localEff.sessions, tokens_per_session: localEff.tokens_per_session,
        cache_read_pct: `${(localEff.cache_read_ratio * 100).toFixed(1)}%`, cost_usd: localEff.cost_usd,
      })
    }
    const snapshot = {
      machine_id: id, hostname: env.HOSTNAME || os.hostname(),
      updated: now.toISOString(), config,
      projects: localProjects, modelRows: localModels, breakdownRows: localBreakdown,
      projectDaily: localProjectDaily, daily,
      history: history.slice(-200), config_audit: configAudit.slice(-100),
    }
    if (!dryRun) {
      fs.mkdirSync(machinesDir, { recursive: true })
      writeAtomic(path.join(machinesDir, `${id}.json`), `${JSON.stringify(snapshot, null, 2)}\n`, 0o644)
    }
    merged = mergeSnapshots([...existing.filter((s) => s.machine_id !== id), snapshot])
  } else {
    merged = {
      projects: localProjects, daily, modelRows: localModels, breakdownRows: localBreakdown,
      projectDaily: localProjectDaily, history: [], configAudit: [], machines: 1,
    }
  }
  result.total = merged.projects.length
  const usedSlugs = new Set()
  const statsByRoot = new Map()
  const vaultProjects = []
  const vaultSlugs = []

  for (const project of merged.projects) {
    const { root } = project
    if (!isRootAllowed(root, canonicalRoots) || !resolveExcludePath(root)) {
      result.skipped += 1
      continue
    }
    const stats = projectStats(root, merged.modelRows, merged.breakdownRows, merged.projectDaily)
    statsByRoot.set(root, stats)
    const target = path.join(root, FILENAME)
    const content = renderUsageFile(project, stats, config, merged.machines)
    const current = readRegularFile(target, 'status file')
    if (current !== content) {
      if (!dryRun) {
        ensureIgnored(root)
        writeAtomic(target, content, 0o600)
      }
      out(`[${dryRun ? 'dry-run' : 'wrote'}] ${target}`)
      result.written += 1
    } else {
      result.unchanged += 1
    }
    vaultProjects.push(project)
    vaultSlugs.push(slugFor(root, usedSlugs))
  }

  if (useVault) {
    const folder = path.join(vaultPath, VAULT_FOLDER)
    const writeVault = (name, content) => {
      const target = path.join(folder, name)
      if (readRegularFile(target, 'vault note') === content) {
        result.vaultUnchanged += 1
        return
      }
      if (!dryRun) {
        fs.mkdirSync(folder, { recursive: true })
        writeAtomic(target, content, 0o644)
      }
      out(`[${dryRun ? 'dry-run' : 'vault'}] ${target}`)
      result.vaultWritten += 1
    }
    vaultProjects.forEach((project, i) => {
      const history = merged.history.filter((h) => h.root === project.root)
      writeVault(`${vaultSlugs[i]}.md`, renderProjectNote(project, vaultSlugs[i], folder, config,
        statsByRoot.get(project.root), history, merged.machines, now))
    })
    const allowedRoots = new Set(vaultProjects.map((p) => p.root))
    const inScope = (row) => allowedRoots.has(row.root)
    const scopedBreakdown = merged.breakdownRows.filter(inScope)
    const models = aggregateModels(merged.modelRows.filter(inScope))
    const breakdown = {
      agents: aggregateBreakdown(scopedBreakdown, 'agent'),
      versions: aggregateBreakdown(scopedBreakdown, 'version'),
      outcomes: aggregateBreakdown(scopedBreakdown, 'outcome'),
    }
    const dayMap = new Map()
    for (const d of merged.projectDaily.filter(inScope)) {
      const acc = dayMap.get(d.day) || { day: d.day, sessions: 0, tokens: 0, cost_usd: 0 }
      acc.sessions += d.sessions
      acc.tokens += d.tokens
      acc.cost_usd += d.cost_usd
      dayMap.set(d.day, acc)
    }
    const scopedDaily = [...dayMap.values()]
      .sort((a, b) => byText(b.day, a.day)).slice(0, 30)
    writeVault(GLOBAL_NOTE, renderGlobalNote(vaultProjects, scopedDaily, vaultSlugs, config,
      models, breakdown, merged.configAudit, merged.machines, now))
    const snapshotData = {
      machines: merged.machines,
      config_signature: config.signature,
      config_files: config.files,
      efficiency: efficiency(vaultProjects),
      projects: vaultProjects.map((p, i) => ({ slug: vaultSlugs[i], ...p })),
      daily: scopedDaily,
      models,
      agents: breakdown.agents,
      versions: breakdown.versions,
      outcomes: breakdown.outcomes,
      history: merged.history,
    }
    writeVault(SNAPSHOT_FILE, `${JSON.stringify(snapshotData, null, 2)}\n`)
    writeVault(INDEX_NOTE, renderIndexNote(vaultProjects, vaultSlugs, merged.machines, now))
  }
  return result
}

/** Read the status file for a single project. */
export function show({ target = process.cwd(), json = false, out = console.log }) {
  const file = path.resolve(target)
  const statusFile = path.join(file, FILENAME)
  const content = readRegularFile(statusFile, 'status file')
  if (content === null) fail(`No ${FILENAME} in ${file}; run sync first`)
  out(json ? JSON.stringify(parseUsageFile(content), null, 2) : content.trimEnd())
}

function parseArgs(argv) {
  const options = {
    command: 'sync', dbPath: null, vaultPath: defaultVaultPath(),
    noVault: false, roots: [], dryRun: false, json: false, quiet: false, positional: [],
  }
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i]
    if (arg === '-h' || arg === '--help') options.command = 'help'
    else if (arg === '--dry-run') options.dryRun = true
    else if (arg === '--json') options.json = true
    else if (arg === '--quiet') options.quiet = true
    else if (arg === '--no-vault') options.noVault = true
    else if (arg === '--db' || arg === '--root' || arg === '--vault') {
      const value = argv[++i]
      if (!value) fail(`${arg} requires a value`)
      if (arg === '--db') options.dbPath = value
      else if (arg === '--vault') options.vaultPath = path.resolve(value)
      else options.roots.push(path.resolve(value))
    } else if (!arg.startsWith('-') && options.command === 'sync' && options.positional.length === 0 && ['sync', 'show'].includes(arg)) {
      options.command = arg
    } else if (!arg.startsWith('-')) {
      options.positional.push(arg)
    } else {
      fail(`Unknown option: ${arg}`)
    }
  }
  return options
}

export function main(argv = process.argv.slice(2), out = console.log) {
  const options = parseArgs(argv)
  if (options.command === 'help') {
    out(HELP.trimEnd())
    return
  }
  if (options.command === 'show') {
    show({ target: options.positional[0] || process.cwd(), json: options.json, out })
    return
  }
  const result = sync({
    dbPath: options.dbPath || defaultDbPath(),
    vaultPath: options.vaultPath,
    noVault: options.noVault,
    roots: options.roots,
    dryRun: options.dryRun,
    out: options.json || options.quiet ? () => {} : out,
  })
  if (options.quiet) return
  out(options.json
    ? JSON.stringify(result)
    : `Synced: ${result.written} written, ${result.unchanged} unchanged, ${result.skipped} skipped (${result.total} projects); vault: ${result.vaultWritten} written, ${result.vaultUnchanged} unchanged`)
}

if (import.meta.main) {
  try {
    main()
  } catch (error) {
    console.error(`project-usage: ${error.message}`)
    process.exitCode = 1
  }
}
