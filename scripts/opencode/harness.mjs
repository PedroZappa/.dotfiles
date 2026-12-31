#!/usr/bin/env node
/**
 * Minimal deterministic runner for Node test specs.
 *
 * Consumes the array-of-spec export shape used by `*.test.mjs`: each module
 * default-exports `[{ name, fn }]`, where `fn` returns a value or a promise.
 * Prints PASS/FAIL lines plus machine-readable `<PREFIX>_FAIL` and
 * `<PREFIX>_RESULT passed=.. failed=.. total=..` records for aggregation by the
 * shell test runner. Never spawns browsers, servers or network activity.
 *
 * @module kit.js.harness
 */

/**
 * Run ordered specs and report results on stdout.
 *
 * Colour is disabled by `NO_COLOR` or `TEST_NO_COLOR`. Failures never throw out
 * of this function; `process.exitCode` is set to 1 when any spec fails. An
 * injectable `out` writer allows deterministic unit tests of the harness.
 *
 * @param {Array<{name: string, fn: Function}>} tests - Ordered specs to run.
 * @param {{out?: function(string): void, prefix?: string}} [options={}] - Output
 *   writer and machine-readable record prefix (default `TEST`).
 * @returns {Promise<{passed: number, failed: number, total: number}>} Counts.
 */
export async function run(tests, options = {}) {
  const out = options.out ?? ((line) => process.stdout.write(`${line}\n`));
  const prefix = options.prefix ?? process.env.TEST_PREFIX ?? 'TEST';
  const useColor = !process.env.NO_COLOR && !process.env.TEST_NO_COLOR;
  /** Wrap `text` in ANSI `code` when colour is enabled. */
  const paint = (code, text) => (useColor ? `\u001b[${code}m${text}\u001b[0m` : text);
  /** Render a thrown value as stack, message or string. */
  const describe = (error) => (error instanceof Error
    ? (error.stack || error.message)
    : String(error));

  let passed = 0;
  let failed = 0;

  for (const entry of tests) {
    try {
      await entry.fn();
      passed += 1;
      out(`${paint(32, 'PASS')}  ${entry.name}`);
    } catch (error) {
      failed += 1;
      const detail = describe(error);
      out(`${paint(31, 'FAIL')}  ${entry.name}`);
      for (const line of detail.split('\n')) out(`  ${line}`);
      out(`${prefix}_FAIL ${entry.name} :: ${detail.split('\n')[0]}`);
    }
  }

  const total = passed + failed;
  out(`\n${paint(1, 'Summary')}: ${paint(32, `${passed} passed`)}, `
    + `${failed > 0 ? paint(31, `${failed} failed`) : `${failed} failed`}, `
    + `${total} total checks`);
  out(`${prefix}_RESULT passed=${passed} failed=${failed} total=${total}`);

  if (failed > 0) process.exitCode = 1;
  return { passed, failed, total };
}
