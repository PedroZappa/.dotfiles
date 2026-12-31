#!/usr/bin/env node
/**
 * Deterministic specs for the opt-in Zedros-Vault wizard.
 *
 * Asserts catalog structure, fixture generation, launcher dispatch, CLI flags,
 * the verdict loop with injected stdio, and multi-log resume precedence without
 * launching Obsidian or requiring a TTY.
 *
 * @module opencode.scripts.vault-wizard.test
 */

import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { run } from './harness.mjs'
import { assert, runChild, withTempDir } from './test-utils.mjs'
import { CASES, TIERS, WIZARD_SPEC, makeLauncher, renderFixture } from './vault-wizard.mjs'
import { loadPassed, runWizard } from './wizard-runtime.mjs'

const HERE = fileURLToPath(new URL('.', import.meta.url))
const SCRIPT = join(HERE, 'vault-wizard.mjs')

/** Build an injected stdio pair from a queue of answers. */
function fakeIo(answers) {
  const queue = [...answers]
  const output = []
  return {
    output,
    io: {
      isTTY: true,
      print: (text) => output.push(text),
      question: async (prompt) => {
        output.push(prompt)
        return queue.shift() ?? 'q'
      },
    },
  }
}

const tests = [
  {
    name: 'catalog has unique ids, known tiers and monotonic complexity',
    fn() {
      const ids = new Set()
      let previous = 0
      const tierIds = new Set(TIERS.map((tier) => tier.id))
      for (const testCase of CASES) {
        assert.ok(!ids.has(testCase.id), `duplicate case id: ${testCase.id}`)
        ids.add(testCase.id)
        assert.ok(tierIds.has(testCase.tier), `unknown tier: ${testCase.tier}`)
        assert.ok(testCase.complexity > previous, `non-increasing complexity: ${testCase.id}`)
        previous = testCase.complexity
        assert.ok(testCase.title && testCase.check && testCase.steps.length > 0, testCase.id)
        assert.ok(testCase.launch && typeof testCase.launch.type === 'string', testCase.id)
      }
      assert.equal(TIERS.length, 4)
      assert.equal(CASES.length, 16)
    },
  },
  {
    name: 'T4 catalog covers template fidelity, placement, duplication and refusal',
    fn() {
      const t4 = CASES.filter((testCase) => testCase.tier === 'T4')
      assert.equal(t4.length, 6)
      assert.deepEqual(t4.map((testCase) => testCase.id), [
        't4-formula-body',
        't4-explain-body',
        't4-placement',
        't4-existing-note',
        't4-intent-routing',
        't4-refusal-recovery',
      ])
      t4.forEach((testCase, index) => {
        assert.equal(testCase.step, index + 1, testCase.id)
        assert.equal(testCase.launch.type, 'none', testCase.id)
        assert.ok(testCase.commands.length > 0, testCase.id)
        assert.match(renderFixture(testCase), /^#   /m)
        assert.match(renderFixture(testCase), /^CHECK: /m)
      })
      assert.match(t4[0].steps.join(' '), /seven sections/)
      assert.match(t4[1].steps.join(' '), /five sections/)
      assert.match(t4[2].steps.join(' '), /frontmatter/)
      assert.match(t4[3].steps.join(' '), /dated heading/)
      assert.match(t4[5].steps.join(' '), /--resume/)
    },
  },
  {
    name: 'renderFixture embeds numbered steps, check and commands as comments',
    fn() {
      const fixture = renderFixture(CASES[0])
      assert.match(fixture, /^# Vault wizard case: t1-index/)
      assert.match(fixture, /1\. In Obsidian/)
      assert.match(fixture, /^CHECK: /m)
      assert.match(fixture, /^#   xdg-open/m)
      assert.match(fixture, /^VERDICT: \[p\]ass/m)
    },
  },
  {
    name: 'makeLauncher dispatches none, obsidian, shell and rejects unknown types',
    fn() {
      const calls = []
      const launcher = makeLauncher('/fake/vault', (cmd, args) => {
        calls.push([cmd, args])
        return { status: 0 }
      })
      assert.equal(launcher({ launch: { type: 'none' } }), null)
      assert.equal(launcher({ launch: { type: 'obsidian', note: 'VAULT_INDEX.md' } }), null)
      assert.match(calls[0][1][0], /^obsidian:\/\/open\?path=/)
      assert.equal(launcher({ launch: { type: 'shell', command: 'true' } }), null)
      assert.equal(calls[1][0], 'bash')
      assert.match(launcher({ launch: { type: 'bogus' } }), /unknown launch type/)
      const failing = makeLauncher('/fake/vault', () => ({ status: 1, stderr: '' }))
      assert.match(failing({ launch: { type: 'shell', command: 'false' } }), /Command failed/)
    },
  },
  {
    name: 'CLI --list and --help print catalog and usage without launching',
    fn() {
      const list = runChild('node', [SCRIPT, '--list'])
      assert.equal(list.status, 0, list.stderr)
      for (const testCase of CASES) assert.ok(list.stdout.includes(testCase.id), testCase.id)
      for (const tier of TIERS) assert.ok(list.stdout.includes(tier.title), tier.title)
      const help = runChild('node', [SCRIPT, '--help'])
      assert.equal(help.status, 0, help.stderr)
      assert.match(help.stdout, /--resume/)
      assert.match(help.stdout, /--no-launch/)
    },
  },
  {
    name: 'verdict loop records pass/fail/skip with ISO timestamps and reasons',
    async fn() {
      await withTempDir(async (dir) => {
        const results = join(dir, 'wizard.jsonl')
        const { io } = fakeIo(['p', 'f', 'bad link', 's', 'headless display'])
        const summary = await runWizard({
          ...WIZARD_SPEC,
          resultsDir: dir,
          launchCase: () => null,
          io,
        }, ['--run', '--only', 't1-index,t1-hub,t1-health', '--results', results])
        assert.equal(summary.pass, 1)
        assert.equal(summary.fail, 1)
        assert.equal(summary.skip, 1)
        const lines = readFileSync(results, 'utf8').trim().split('\n').map((l) => JSON.parse(l))
        assert.equal(lines.length, 3)
        assert.deepEqual(lines.map((l) => l.status), ['pass', 'fail', 'skip'])
        assert.equal(lines[1].note, 'bad link')
        assert.equal(lines[2].note, 'headless display')
        for (const line of lines) {
          assert.equal(line.version, WIZARD_SPEC.version)
          assert.ok(!Number.isNaN(Date.parse(line.at)))
          assert.ok(line.case_id && line.title && line.tier)
        }
      }, 'vault-wizard-test-')
    },
  },
  {
    name: 'resume aggregates all logs with latest verdict precedence',
    async fn() {
      await withTempDir(async (dir) => {
        const first = join(dir, 'first.jsonl')
        const second = join(dir, 'second.jsonl')
        writeFileSync(first, JSON.stringify({ case_id: 't1-index', status: 'pass' }) + '\n')
        writeFileSync(second, [
          JSON.stringify({ case_id: 't1-index', status: 'fail', note: 'later regression' }),
          JSON.stringify({ case_id: 't1-hub', status: 'pass' }),
          JSON.stringify({ case_id: 't1-health', status: 'note', note: 'comment only' }),
        ].join('\n') + '\n')
        const passed = loadPassed([first, second])
        assert.deepEqual([...passed].sort(), ['t1-hub'])
        const { io } = fakeIo(['p', 'p', 'q'])
        const summary = await runWizard({
          ...WIZARD_SPEC,
          resultsDir: dir,
          launchCase: () => null,
          io,
        }, ['--run', '--resume', '--only', 't1-index,t1-hub,t1-health'])
        assert.equal(summary.cases, 2)
        assert.ok(summary.resultsFile.includes(dir))
        assert.ok(readFileSync(summary.resultsFile, 'utf8').includes('t1-health'))
      }, 'vault-wizard-test-')
    },
  },
  {
    name: '--no-launch prints case details twice without calling launchCase',
    async fn() {
      await withTempDir(async (dir) => {
        const { io, output } = fakeIo(['r', 'p'])
        const summary = await runWizard({
          ...WIZARD_SPEC,
          resultsDir: dir,
          launchCase: () => { throw new Error('must not launch') },
          io,
        }, ['--run', '--only', 't1-index', '--no-launch', '--results', join(dir, 'r.jsonl')])
        assert.equal(summary.pass, 1)
        assert.equal(output.join('').split('CHECK:').length - 1, 2)
      }, 'vault-wizard-test-')
    },
  },
]

await run(tests, { prefix: 'VAULTWIZARD' })
