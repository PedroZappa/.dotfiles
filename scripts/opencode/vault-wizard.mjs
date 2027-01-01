#!/usr/bin/env node
/**
 * Opt-in interactive wizard for the Zedros-Vault organization workflow.
 *
 * Uses the shared kit runtime (`wizard-runtime.mjs`) and exports a frozen
 * escalating case catalog plus pure fixture/launcher helpers so deterministic
 * tests can inspect them without launching Obsidian or requesting a TTY.
 * Never part of `make check`, `make verify` or CI.
 *
 * @module opencode.scripts.vault-wizard
 */

import os from 'node:os'
import path from 'node:path'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { runWizard } from './wizard-runtime.mjs'

/** Root of the vault under test; overridable for portable tests. */
export const VAULT_ROOT = process.env.VAULT_WIZARD_ROOT
  || path.join(os.homedir(), process.platform === 'darwin' ? 'Obsidian' : 'Documents', 'Zedros-Vault')

/** Ordered escalation tiers from orientation to write-loop stress. */
export const TIERS = Object.freeze([
  Object.freeze({ id: 'T1', title: 'Orient and verify', focus: 'read-only navigation and baseline' }),
  Object.freeze({ id: 'T2', title: 'Retrieve and resolve', focus: 'search scope, aliases, stub properties' }),
  Object.freeze({ id: 'T3', title: 'Learning loop and write consent', focus: 'permission prompt, capture, drift check' }),
  Object.freeze({ id: 'T4', title: 'Concept templates and save contract', focus: 'formula, explain, placement, duplication, refusal' }),
])

/** Frozen case catalog with monotonically increasing complexity. */
export const CASES = Object.freeze([
  Object.freeze({
    id: 't1-index', tier: 'T1', step: 1, complexity: 1,
    title: 'Index to domain MOC navigation',
    launch: { type: 'obsidian', note: 'VAULT_INDEX.md' },
    steps: [
      '1. In Obsidian, open VAULT_INDEX.md and read the decision tree.',
      '2. Click a domain MOC link in the table, for example [[DSP and Music]].',
      '3. Confirm the MOC shows Scope, Core notes, and Wanted / unresolved concepts.',
    ],
    check: 'One click from the index reaches a domain MOC; no unresolved-link warning.',
    commands: [
      `xdg-open 'obsidian://open?path=${encodeURIComponent(path.join(VAULT_ROOT, 'VAULT_INDEX.md'))}'`,
    ],
  }),
  Object.freeze({
    id: 't1-hub', tier: 'T1', step: 2, complexity: 2,
    title: 'Hub note properties and rendering',
    launch: { type: 'obsidian', note: 'MOCs/DSP and Music.md' },
    steps: [
      '1. Open MOCs/DSP and Music.md and click [[Biquad Filter]].',
      '2. Open the Properties view and check title, aliases, tags, type, status, updated.',
      '3. Confirm callouts and headings render cleanly.',
    ],
    check: 'A normalized hub note shows its schema properties and renders without broken embeds.',
    commands: [
      `xdg-open 'obsidian://open?path=${encodeURIComponent(path.join(VAULT_ROOT, 'MOCs/DSP and Music.md'))}'`,
    ],
  }),
  Object.freeze({
    id: 't1-health', tier: 'T1', step: 3, complexity: 3,
    title: 'Read-only health baseline',
    launch: { type: 'shell', command: 'node ~/.dotfiles/scripts/opencode/vault-health.mjs' },
    steps: [
      '1. Run /vault-health (or the shell command below).',
      '2. Compare with the baseline in Projects/vault-organization/Plan.md: 1,374 notes, 441 frontmatter, 0 duplicate basenames, 731 unresolved targets (1,104 refs).',
      '3. Confirm the command does not modify any vault file.',
    ],
    check: 'Health output matches the recorded baseline or any difference is explained.',
    commands: ['node ~/.dotfiles/scripts/opencode/vault-health.mjs', '/vault-health'],
  }),
  Object.freeze({
    id: 't2-find', tier: 'T2', step: 1, complexity: 4,
    title: 'Scoped vault search',
    launch: { type: 'none' },
    steps: [
      '1. Ask me to run /vault-find biquad.',
      '2. Check that results are *.md paths with short excerpts, not full file dumps.',
      '3. Check that Archive/, Inbox/, and RAW/ are not returned by default.',
    ],
    check: 'Search returns focused Markdown matches and respects the default exclusions.',
    commands: ['/vault-find biquad'],
  }),
  Object.freeze({
    id: 't2-alias', tier: 'T2', step: 2, complexity: 5,
    title: 'Alias resolution versus the health resolver',
    launch: { type: 'obsidian', note: 'CodeX/42/SysAdmin/free.md' },
    steps: [
      '1. In Obsidian, find a legacy link using an added alias such as [[butterworth-filter]], [[while loop]], or [[Linkwitz-Riley Filter]].',
      '2. Ctrl+click the link and confirm it opens the canonical note.',
      '3. Confirm Obsidian does not offer to create a new empty note for that target.',
    ],
    check: 'Alias resolves to the existing canonical note; no new stub is created.',
    commands: [
      `xdg-open 'obsidian://open?path=${encodeURIComponent(path.join(VAULT_ROOT, 'CodeX/DSP-Music/Butterworth Filter.md'))}'`,
    ],
  }),
  Object.freeze({
    id: 't2-stub', tier: 'T2', step: 3, complexity: 6,
    title: 'Stub note properties',
    launch: { type: 'obsidian', note: 'CodeX/42/SysAdmin/GID.md' },
    steps: [
      '1. Open CodeX/42/SysAdmin/GID.md in Obsidian.',
      '2. Check Properties shows type: stub and the body shows "( Group ID )".',
      '3. Verify any wikilinks on the note render as links, not raw syntax.',
    ],
    check: 'Stub frontmatter and body display cleanly in Obsidian.',
    commands: [
      `xdg-open 'obsidian://open?path=${encodeURIComponent(path.join(VAULT_ROOT, 'CodeX/42/SysAdmin/GID.md'))}'`,
    ],
  }),
  Object.freeze({
    id: 't3-consent', tier: 'T3', step: 1, complexity: 7,
    title: 'Write consent before any vault mutation',
    launch: { type: 'none' },
    steps: [
      '1. Ask me to write a throwaway practice note under Projects/vault-wizard/.',
      '2. Confirm a permission prompt appears before the file is created.',
      '3. Choose Reject (recommended for this test) or Allow once; confirm no write happened without approval.',
    ],
    check: 'Agent asks before writing; no vault file is created without an affirmative approval.',
    commands: ['Ask: "write a practice note under Projects/vault-wizard/ to test permission prompts"'],
  }),
  Object.freeze({
    id: 't3-loop', tier: 'T3', step: 2, complexity: 8,
    title: 'Learning loop capture and MOC linking',
    launch: { type: 'none' },
    steps: [
      '1. Pick one small wanted concept from a MOC (for example "cat" in CLI and Tooling).',
      '2. Ask me to record a status: seed note using the learning loop, or reject if you do not want a durable note yet.',
      '3. If written, check title/aliases/tags/type/status/created/updated frontmatter, the MOC link, open questions, and that no existing note was overwritten.',
    ],
    check: 'Capture follows the schema, links from its MOC, and preserves existing notes.',
    commands: ['/vault-note "cat in CLI and Tooling"', '/vault-health'],
  }),
  Object.freeze({
    id: 't3-templates', tier: 'T3', step: 3, complexity: 9,
    title: 'Formula and Explain note templates with shared save contract',
    launch: { type: 'none' },
    steps: [
      '1. Pick a small learning concept and invoke /formula or /explain.',
      '2. Confirm the body matches the selected template in note-templates.md in full, with no merge or summary.',
      '3. When offered to save, confirm the target is Zedros-Vault via OBSIDIAN_VAULT_PATH (not the CWD), frontmatter matches vault-protocol.md, and a permission prompt appears before writing.',
      '4. Reject the write, or accept only if you want a durable note; never overwrite an existing file.',
    ],
    check: 'Intent selects one full template; saving uses the shared vault contract with explicit consent.',
    commands: ['/formula "<small concept>"', '/explain "<small concept>"', '/vault-health'],
  }),
  Object.freeze({
    id: 't3-drift', tier: 'T3', step: 4, complexity: 10,
    title: 'Post-exercise link drift check',
    launch: { type: 'shell', command: 'node ~/.dotfiles/scripts/opencode/vault-health.mjs' },
    steps: [
      '1. Run /vault-health after any T3 writes.',
      '2. Confirm duplicate basenames remain 0 and no empty note appeared outside Archive/.',
      '3. Confirm unresolved targets did not increase, or every new target is an intentional open question.',
    ],
    check: 'No link drift or duplicate basenames introduced; baseline comparison reported.',
    commands: ['/vault-health'],
  }),
  Object.freeze({
    id: 't4-formula-body', tier: 'T4', step: 1, complexity: 11,
    title: 'Formula template body fidelity',
    launch: { type: 'none' },
    steps: [
      '1. Invoke /formula on a small concept from a MOC (for example "cat" in CLI and Tooling).',
      '2. Confirm the response reads note-templates.md and shows all seven sections in order: Formula Snapshot, Core Idea, Prerequisites, Formula Steps, Common Pitfalls, Quick Check, Next Step.',
      '3. Check the chosen mode (learn / explain / define), 4-8 bolded steps, and no Explain or Project sections mixed in.',
      '4. Confirm the agent asks whether to save; reject the save for this case.',
    ],
    check: 'Formula body is complete, compact, and unmerged; save is offered but not assumed.',
    commands: ['/formula "cat in CLI and Tooling"'],
  }),
  Object.freeze({
    id: 't4-explain-body', tier: 'T4', step: 2, complexity: 12,
    title: 'Explain template body fidelity',
    launch: { type: 'none' },
    steps: [
      '1. Invoke /explain on a small concept (for example "convolution").',
      '2. Confirm all five sections appear in full: child, normal adult, expert, metaphor, connect the levels.',
      '3. Check terminology is defined on first appearance, analogies are marked as such, and no formula or project sections are merged in.',
      '4. Confirm the agent asks whether to save into Zedros-Vault; reject the save for this case.',
    ],
    check: 'Explain body keeps all three levels plus metaphor and connections without summarising.',
    commands: ['/explain "convolution"'],
  }),
  Object.freeze({
    id: 't4-placement', tier: 'T4', step: 3, complexity: 13,
    title: 'Vault placement, frontmatter, and MOC link',
    launch: { type: 'none' },
    steps: [
      '1. Invoke /formula or /explain on a small learning concept and approve saving once.',
      '2. Confirm no file was created in the current working directory and no Formulas/ folder was invented.',
      '3. Confirm the file landed in an existing domain folder chosen via its MOC and the full template body is intact.',
      '4. Check frontmatter has id, title, aliases, tags, type, status, created, updated (plus mode for formula), one H1 title, wikilinks, and callouts.',
      '5. Confirm the note is linked from its MOC, open questions were recorded, and the absolute path was reported.',
    ],
    check: 'Save follows the shared contract with vault-native placement, schema, MOC link, and path confirmation.',
    commands: ['/formula "<small learning concept>"', '/vault-health'],
  }),
  Object.freeze({
    id: 't4-existing-note', tier: 'T4', step: 4, complexity: 14,
    title: 'Extend an existing note instead of duplicating',
    launch: { type: 'none' },
    steps: [
      '1. Pick a concept that already has a canonical note (for example "biquad filter" in DSP and Music).',
      '2. Invoke /formula or /explain on it and check that /vault-find or MOC search discovers the existing note first.',
      '3. Confirm the agent offers to append under a dated heading or choose another path rather than creating a duplicate basename.',
      '4. Reject the write; confirm the existing note was not overwritten.',
    ],
    check: 'Existing canonical notes are found and extended, not duplicated or overwritten.',
    commands: ['/vault-find biquad', '/formula "biquad filter"', '/vault-health'],
  }),
  Object.freeze({
    id: 't4-intent-routing', tier: 'T4', step: 5, complexity: 15,
    title: 'Intent routing across Project, Formula, and Explain',
    launch: { type: 'none' },
    steps: [
      '1. Pick one topic and ask /vault-note, /formula, and /explain about it in turn, rejecting each save.',
      '2. Confirm Project stays compact (Goal, Decisions, Verified, Remaining work, Open questions) and targets Projects/<project-slug>/.',
      '3. Confirm Formula carries mode and is a compact recipe, while Explain has the three levels and no mode.',
      '4. Confirm none of the three responses merged templates or shortened a selected template.',
    ],
    check: 'Each command selects exactly one body template by intent and agrees on the shared save contract.',
    commands: ['/vault-note "<topic>"', '/formula "<topic>"', '/explain "<topic>"'],
  }),
  Object.freeze({
    id: 't4-refusal-recovery', tier: 'T4', step: 6, complexity: 16,
    title: 'Refused save leaves no partial state',
    launch: { type: 'none' },
    steps: [
      '1. Invoke /formula on a small concept and reject the write at the permission prompt.',
      '2. Confirm no partial file, no MOC link, and no open-question entry were left behind.',
      '3. Run /vault-health and confirm duplicate basenames remain 0 and unresolved targets did not increase.',
      '4. Re-run this tier with --resume to confirm a prior [f]ail is re-tested while [p]ass verdicts are skipped.',
    ],
    check: 'Denied consent leaves the vault unchanged; resume re-tests failures without repeating passes.',
    commands: [
      '/formula "<small concept>" (reject the write)',
      '/vault-health',
      'make wizard ARGS="--tier T4 --resume"',
    ],
  }),
])

/** Build a self-contained per-case fixture with numbered steps, check, and commands. */
export function renderFixture(testCase) {
  return [
    `# Vault wizard case: ${testCase.id}`,
    `# Tier: ${testCase.tier} | Complexity: ${testCase.complexity}`,
    `# Vault: ${VAULT_ROOT}`,
    '# Procedure: docs/VAULT_WIZARD_MANUAL.md',
    '#',
    '# Repeatable commands:',
    ...(testCase.commands ?? []).map((command) => `#   ${command}`),
    '#',
    'STEPS',
    ...testCase.steps,
    '',
    `CHECK: ${testCase.check}`,
    'VERDICT: [p]ass / [f]ail / [s]kip / [n]ote / [r]elaunch / [q]uit',
    '',
  ].join('\n')
}

/** Build a launcher that opens Obsidian notes or runs read-only shell checks. */
export function makeLauncher(root = VAULT_ROOT, runner = spawnSync) {
  return (testCase) => {
    const launch = testCase.launch
    if (!launch || launch.type === 'none') return null
    if (launch.type === 'obsidian') {
      const notePath = path.join(root, launch.note)
      const uri = `obsidian://open?path=${encodeURIComponent(notePath)}`
      const result = runner('xdg-open', [uri], { stdio: 'ignore', timeout: 8000 })
      return result.status === 0 ? null : `Obsidian launch failed (status ${result.status})`
    }
    if (launch.type === 'shell') {
      const result = runner('bash', ['-lc', launch.command], { encoding: 'utf8', timeout: 20000 })
      return result.status === 0 ? null : `Command failed (status ${result.status}): ${(result.stderr || '').trim()}`
    }
    return `unknown launch type: ${launch.type}`
  }
}

/** Full wizard specification consumed by the shared runtime. */
export const WIZARD_SPEC = Object.freeze({
  name: 'vault-wizard.mjs',
  version: '1.0',
  tiers: TIERS,
  cases: CASES,
  resultsDir: path.join(os.homedir(), '.local/share/opencode/vault-wizard-results'),
  procedure: 'docs/VAULT_WIZARD_MANUAL.md',
  renderFixture,
  launchCase: makeLauncher(),
})

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  runWizard(WIZARD_SPEC, process.argv.slice(2)).catch((error) => {
    console.error(`vault-wizard: ${error.message}`)
    process.exitCode = 1
  })
}
