#!/usr/bin/env node
/**
 * Shared helpers for deterministic Node test suites.
 *
 * Distilled from recurring patterns in helper specs: strict assertions, isolated
 * temp directories with guaranteed cleanup, colour-neutral child processes,
 * JSONL result logs, and parsing of the `<PREFIX>_RESULT` summary line emitted
 * by `harness.mjs`. No test framework or third-party dependency required.
 *
 * @module kit.js.test-utils
 */

import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, sep } from 'node:path';

export { assert };

/**
 * Run a callback inside a fresh temp directory, always removing it afterwards.
 *
 * @param {function(string): (any|Promise<any>)} fn - Receives absolute dir path.
 * @param {string} [prefix='proj-test-'] - mkdtemp prefix.
 * @returns {Promise<any>} The callback's resolved value.
 */
export async function withTempDir(fn, prefix = 'proj-test-') {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  try {
    return await fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/**
 * Spawn a local child with colour disabled and captured UTF-8 output.
 *
 * @param {string} command - Executable name.
 * @param {string[]} [args=[]] - Argument list.
 * @param {object} [options={}] - Additional spawnSync options.
 * @returns {{status: number|null, stdout: string, stderr: string, error?: Error}}
 *   Child outcome.
 */
export function runChild(command, args = [], options = {}) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    ...options,
    env: { ...process.env, NO_COLOR: '1', ...(options.env ?? {}) },
  });
  return {
    status: result.status,
    stdout: result.stdout ?? '',
    stderr: result.stderr ?? '',
    ...(result.error ? { error: result.error } : {}),
  };
}

/**
 * Read a JSONL log into an array of parsed records, ignoring blank lines.
 *
 * @param {string} file - Absolute path to the log.
 * @returns {object[]} Records in file order.
 */
export function readJsonl(file) {
  if (!existsSync(file)) return [];
  return readFileSync(file, 'utf8')
    .split('\n')
    .filter((line) => line.trim() !== '')
    .map((line) => JSON.parse(line));
}

/**
 * Append one record to a JSONL log, creating its parent directory if needed.
 *
 * @param {string} file - Absolute path to the log.
 * @param {object} record - Serializable record.
 * @returns {void}
 */
export function appendJsonl(file, record) {
  mkdirSync(dirname(file), { recursive: true });
  appendFileSync(file, `${JSON.stringify(record)}\n`);
}

/**
 * Parse a `<PREFIX>_RESULT passed=.. failed=.. total=..` summary line.
 *
 * @param {string} output - Captured stdout from `run.mjs`.
 * @param {string} [prefix='TEST'] - Machine-readable record prefix.
 * @returns {{passed: number, failed: number, total: number}} Parsed counts.
 */
export function parseResult(output, prefix = 'TEST') {
  const line = output.split('\n').find((entry) => entry.startsWith(`${prefix}_RESULT `));
  assert.ok(line, `missing ${prefix}_RESULT line`);
  /** @type {Record<string, number>} */
  const counts = {};
  for (const key of ['passed', 'failed', 'total']) {
    const match = new RegExp(`${key}=([0-9]+)`).exec(line);
    assert.ok(match, `missing ${key} in ${prefix}_RESULT`);
    counts[key] = Number(match[1]);
  }
  return { passed: counts.passed, failed: counts.failed, total: counts.total };
}

/**
 * Normalise a path for assertions across platforms.
 *
 * @param {string} value - Path to normalise.
 * @returns {string} Forward-slash path.
 */
export function portablePath(value) {
  return sep === '\\' ? value.replaceAll('\\', '/') : value;
}

/**
 * Return the basename of a path for compact diagnostics.
 *
 * @param {string} value - Path or identifier.
 * @returns {string} Final path segment.
 */
export function shortName(value) {
  return basename(value);
}
