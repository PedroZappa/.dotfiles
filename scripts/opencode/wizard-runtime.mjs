#!/usr/bin/env node
/**
 * Generic engine for opt-in interactive human-testing wizards.
 *
 * Implements the wizard contract from AGENTS.md: escalating frozen catalogs,
 * pure exported helpers, per-case generated fixtures printed before and after
 * launch, the `[p]ass/[f]ail/[s]kip/[n]ote/[r]elaunch/[q]uit` protocol, and
 * machine-readable JSONL verdict logs. Never part of `check`, `verify` or CI.
 *
 * Copy to `scripts/wizard-runtime.mjs`; each `scripts/*-wizard.mjs` then exports
 * frozen `TIERS` / `CASES` and calls `runWizard(...)` from one short CLI block.
 *
 * @module kit.js.wizard-runtime
 */

import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { createInterface } from 'node:readline/promises';
import { bold, cyan, dim, magenta, verdict_keys, verdict_prompt } from './wizard-colors.mjs';

/**
 * @typedef {object} WizardTier
 * @property {string} id - Short tier id such as T1 or STRESS.
 * @property {string} title - Human-readable tier title.
 * @property {string} [focus] - What the tier exercises.
 */

/**
 * @typedef {object} WizardCase
 * @property {string} id - Stable identifier used by --only and result logs.
 * @property {string} tier - Owning tier id.
 * @property {number} [step] - Position inside the tier.
 * @property {number} complexity - Monotonically increasing escalation annotation.
 * @property {string} title - Short human-readable case title.
 * @property {string[]} steps - Numbered manual verification instructions.
 * @property {string} check - Expected-result summary.
 * @property {string[]} [commands] - Copyable repeatable commands.
 */

/**
 * @typedef {object} WizardOptions
 * @property {string} name - Human-readable wizard name.
 * @property {string} version - Version stamped on every JSONL verdict record.
 * @property {ReadonlyArray<WizardTier>} tiers - Ordered escalation tiers.
 * @property {ReadonlyArray<WizardCase>} cases - Frozen case catalog.
 * @property {string} resultsDir - Directory holding JSONL verdict logs.
 * @property {function(WizardCase, string|null, object): (string|null)} launchCase
 *   Launch one case; return a problem description or null on success.
 * @property {function(WizardCase): string} [renderFixture] - Build the per-case
 *   fixture buffer written to a temp file before launch.
 * @property {string} [procedure] - Procedure doc path shown in the banner.
 * @property {{isTTY?: boolean, print?: function(string): void,
 *   question?: function(string): Promise<string>}} [io] - Optional stdio
 *   overrides that allow deterministic tests of the verdict loop without a TTY.
 */

/** @typedef {ReturnType<typeof parseWizardArgs>} ParsedWizardArgs */

/**
 * Parse standard wizard flags.
 *
 * @param {string[]} argv - Arguments after the script name.
 * @returns {{help: boolean, list: boolean, run: boolean, noLaunch: boolean,
 *   resume: boolean, only: string|null, tier: string|null, results: string|null}}
 *   Parsed options.
 */
export function parseWizardArgs(argv) {
  /** @type {{help: boolean, list: boolean, run: boolean, noLaunch: boolean,
   *   resume: boolean, only: string|null, tier: string|null, results: string|null}} */
  const options = {
    help: false, list: false, run: false, noLaunch: false,
    resume: false, only: null, tier: null, results: null,
  };
  /** Require and return the value following a flag, rejecting missing values. */
  const valueFor = (flag, i) => {
    const value = argv[i + 1];
    if (!value || value.startsWith('--')) {
      throw new Error(`${flag} requires a value`);
    }
    return value;
  };
  for (let i = 0; i < argv.length; i += 1) {
    switch (argv[i]) {
      case '-h': case '--help': options.help = true; break;
      case '--list': options.list = true; break;
      case '--run': options.run = true; break;
      case '--no-launch': options.noLaunch = true; break;
      case '--resume': options.resume = true; break;
      case '--only': options.only = valueFor('--only', i); i += 1; break;
      case '--tier': options.tier = valueFor('--tier', i); i += 1; break;
      case '--results': options.results = valueFor('--results', i); i += 1; break;
      default: throw new Error(`unknown option: ${argv[i]}`);
    }
  }
  return options;
}

/**
 * Render the standard help text.
 *
 * @param {string} name - Script name, e.g. `foo-wizard.mjs`.
 * @returns {string} Help text.
 */
export function usage(name) {
  return [
    `Usage: node scripts/${name} --run`,
    '',
    '  --run          Start the interactive walk (requires a TTY)',
    '  --list         List tiers and cases without launching',
    '  --only <ids>   Comma-separated case id substrings',
    '  --tier <id>    Restrict to one tier',
    '  --resume       Skip cases already marked pass in the last log',
    '  --no-launch    Print case details instead of launching',
    '  --results <f>  Write verdicts to this JSONL file',
    '  -h, --help     Print this help',
  ].join('\n');
}

/**
 * List saved JSONL result logs in ascending filename order.
 *
 * @param {string} resultsDir - Directory holding result logs.
 * @returns {string[]} Absolute paths of `.jsonl` logs.
 */
export function resultFiles(resultsDir) {
  if (!existsSync(resultsDir)) return [];
  return readdirSync(resultsDir)
    .filter((name) => name.endsWith('.jsonl'))
    .map((name) => join(resultsDir, name))
    .sort();
}

/**
 * Append one verdict record stamped with `version` and an ISO timestamp.
 *
 * @param {string} file - Absolute path of the result log.
 * @param {string} version - Version stamped on every record.
 * @param {{case_id: string, status: string, note?: string, title?: string,
 *   tier?: string}} record - Verdict fields.
 * @returns {void}
 */
export function appendResult(file, version, record) {
  mkdirSync(dirname(file), { recursive: true });
  appendFileSync(file, `${JSON.stringify({
    version, at: new Date().toISOString(), ...record,
  })}\n`);
}

/**
 * Collect case ids whose latest verdict is a pass across JSONL result logs.
 *
 * Reads every log in chronological order so a single failed or note-only tail
 * log never hides earlier passes; a later fail or skip overrides an earlier
 * pass, while notes leave the recorded verdict unchanged.
 *
 * @param {string|string[]} files - Absolute path(s) of result logs in chronological order.
 * @returns {Set<string>} Case ids whose latest verdict is a pass.
 */
export function loadPassed(files) {
  const paths = Array.isArray(files) ? files : [files];
  /** @type {Map<string, string>} */
  const latest = new Map();
  for (const file of paths) {
    if (!file || !existsSync(file)) continue;
    for (const line of readFileSync(file, 'utf8').split('\n')) {
      if (!line.trim()) continue;
      const record = JSON.parse(line);
      if (!record.case_id || !record.status || record.status === 'note') continue;
      latest.set(record.case_id, record.status);
    }
  }
  const passed = new Set();
  for (const [caseId, status] of latest) {
    if (status === 'pass' || status === 'p') passed.add(caseId);
  }
  return passed;
}

/**
 * Select cases by `--tier`, `--only` and `--resume`.
 *
 * @param {ParsedWizardArgs} options - Parsed CLI options.
 * @param {ReadonlyArray<WizardCase>} cases - Frozen case catalog.
 * @param {Set<string>} [passed=new Set()] - Case ids already passed.
 * @returns {WizardCase[]} Selected cases in catalog order.
 */
export function selectCases(options, cases, passed = new Set()) {
  let selected = [...cases];
  if (options.tier) selected = selected.filter((item) => item.tier === options.tier);
  if (options.only) {
    const needles = options.only.split(',')
      .map((value) => value.trim().toLowerCase())
      .filter(Boolean);
    selected = selected.filter((item) => needles.some(
      (needle) => item.id.toLowerCase().includes(needle),
    ));
  }
  if (options.resume) selected = selected.filter((item) => !passed.has(item.id));
  if (selected.length === 0) throw new Error('no case matches the requested filters');
  return selected;
}

/**
 * Print one case's commands, numbered steps and expected check.
 *
 * @param {WizardCase} testCase - Case to display.
 * @param {number} index - Zero-based position in the selected list.
 * @param {number} total - Number of selected cases.
 * @param {ReadonlyArray<WizardTier>} tiers - Tier metadata for the heading.
 * @param {string|null} [fixture=null] - Generated fixture path, if any.
 * @param {function(string): void} [write] - Output writer for test injection.
 * @returns {void}
 */
export function printCase(testCase, index, total, tiers, fixture = null,
  write = (text) => process.stdout.write(text)) {
  const tier = tiers.find((item) => item.id === testCase.tier);
  write(`\n${bold(`[${index + 1}/${total}]`)} `
    + `${cyan(`Tier ${testCase.tier} — ${tier?.title ?? '(unknown tier)'}`)}: `
    + `${bold(testCase.id)} — ${testCase.title}\n`);
  if (fixture) write(`  fixture: ${fixture}\n`);
  for (const command of testCase.commands ?? []) {
    write(`  shell: ${command}\n`);
  }
  for (const step of testCase.steps) write(`  ${step}\n`);
  write(`  ${magenta('CHECK:')} ${testCase.check}\n`);
}

/**
 * Run the interactive wizard walk.
 *
 * Verdicts are appended as one JSON line per result. `q` quits early while
 * keeping results recorded so far; `r` relaunches the current case; `n` records
 * a free-form note without advancing. Requires a TTY for `--run`.
 *
 * @param {WizardOptions} spec - Wizard definition.
 * @param {string[]} argv - CLI arguments excluding the script name.
 * @returns {Promise<{pass: number, fail: number, skip: number, note: number,
 *   resultsFile: string, cases: number}|void>} Verdict totals on `--run`,
 *   or nothing for `--help`/`--list`.
 */
export async function runWizard(spec, argv) {
  const write = spec.io?.print ?? ((text) => process.stdout.write(text));
  const options = parseWizardArgs(argv);
  if (options.help || (!options.list && !options.run)) {
    write(`${usage(spec.name)}\n`);
    return;
  }
  if (options.list) {
    for (const tier of spec.tiers) {
      write(`\n${cyan(tier.id)} — ${bold(tier.title)} `
        + `${dim(tier.focus ? `(${tier.focus})` : '')}\n`);
      for (const testCase of spec.cases.filter((item) => item.tier === tier.id)) {
        write(`  ${testCase.id}  ${testCase.title}\n`);
      }
    }
    return;
  }
  if ((spec.io?.isTTY ?? Boolean(process.stdin.isTTY)) === false) {
    throw new Error('--run needs an interactive terminal; use --list or --help instead');
  }

  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const resultsFile = options.results || join(spec.resultsDir, `${stamp}.jsonl`);
  const passed = options.resume
    ? loadPassed(options.results ? [options.results] : resultFiles(spec.resultsDir))
    : new Set();
  const cases = selectCases(options, spec.cases, passed);
  /** @type {{question: function(string): Promise<string>, close: function(): void}} */
  const prompt = spec.io?.question
    ? { question: spec.io.question, close() {} }
    : createInterface({ input: process.stdin, output: process.stdout });
  /** @type {Record<string, 'pass'|'fail'|'skip'>} */
  const responses = { p: 'pass', pass: 'pass', f: 'fail', fail: 'fail', s: 'skip', skip: 'skip' };
  /** @type {Record<'pass'|'fail'|'skip'|'note', number>} */
  const totals = { pass: 0, fail: 0, skip: 0, note: 0 };
  const failures = [];
  const workDir = spec.renderFixture
    ? mkdtempSync(join(tmpdir(), `${spec.name.replace(/[^a-z0-9-]/gi, '-')}-`))
    : null;

  write(`${cyan(`${spec.name}:`)} ${cases.length} case(s)\n`);
  write(`${cyan('Results:')} ${resultsFile}\n`);
  write(`Tiers escalate from baseline to stress. Do not skip ahead.\n`);
  if (spec.procedure) write(`Procedure: ${spec.procedure}\n\n`);

  /** Print the final verdict counts and result log path. */
  const summarize = () => {
    write(`\n${bold('Result:')} ${totals.pass} pass, ${totals.fail} fail, `
      + `${totals.skip} skip, ${totals.note} note\n`);
    if (failures.length > 0) write(`${magenta('Failures:')} ${failures.join(', ')}\n`);
    write(`${dim('Saved:')} ${resultsFile}\n`);
    return { ...totals, resultsFile, cases: cases.length };
  };

  try {
    for (const [index, testCase] of cases.entries()) {
      const fixture = spec.renderFixture && workDir
        ? join(workDir, `${testCase.id}.txt`)
        : null;
      if (fixture && spec.renderFixture) writeFileSync(fixture, spec.renderFixture(testCase));

      /** Print details again after relaunch; alternate screens can erase the first print. */
      const relaunch = (initial = false) => {
        if (options.noLaunch) {
          if (!initial) {
            write(dim('  --no-launch: case details repeated instead of launching.\n'));
            printCase(testCase, index, cases.length, spec.tiers, fixture, write);
          }
          return;
        }
        let problem = null;
        try {
          problem = spec.launchCase(testCase, fixture, options);
        } catch (error) {
          problem = error instanceof Error ? error.message : String(error);
        }
        if (problem) {
          write(`  ${magenta('WARN:')}  ${problem}; record skip if it is an environment limitation\n`);
        }
        printCase(testCase, index, cases.length, spec.tiers, fixture, write);
      };

      printCase(testCase, index, cases.length, spec.tiers, fixture, write);
      relaunch(true);

      /** @type {'pass'|'fail'|'skip'|null} */
      let status = null;
      while (status === null) {
        const answer = (await prompt.question(verdict_prompt())).trim().toLowerCase();
        if (answer === 'r' || answer === 'relaunch') {
          relaunch();
          continue;
        }
        if (answer === 'q' || answer === 'quit') {
          write(dim('Stopping early; results so far are saved.\n'));
          return summarize();
        }
        if (answer === 'n' || answer === 'note') {
          const note = await prompt.question(magenta('  note: '));
          appendResult(resultsFile, spec.version, {
            case_id: testCase.id, status: 'note', note,
            title: testCase.title, tier: testCase.tier,
          });
          totals.note += 1;
          continue;
        }
        if (Object.hasOwn(responses, answer)) {
          status = responses[answer];
          continue;
        }
        write(verdict_keys());
      }

      const note = status === 'pass' ? '' : (await prompt.question(dim('  reason (optional): '))).trim();
      appendResult(resultsFile, spec.version, {
        case_id: testCase.id, title: testCase.title, tier: testCase.tier, status,
        ...(note ? { note } : {}),
      });
      totals[status] += 1;
      if (status === 'fail') failures.push(testCase.id);
    }
  } finally {
    prompt.close();
    if (workDir) rmSync(workDir, { recursive: true, force: true });
  }
  return summarize();
}
