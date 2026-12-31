#!/usr/bin/env node
/**
 * ANSI colour helpers shared by human-facing Node scripts.
 *
 * Colours come from colors/zedro-dracula.toml (generated). Enabled only when
 * stdout is a TTY or `FORCE_COLOR` is set; `NO_COLOR` and `TEST_NO_COLOR`
 * always disable it. Helpers wrap whole strings so generated files, paths and
 * JSONL verdict logs stay byte-for-byte deterministic under captured output.
 *
 * @module kit.js.wizard-colors
 */

/** @type {Record<string, string>} SGR parameter strings from the global palette. */
const CODES = Object.freeze({
  bold: '1',
  dim: '2',
  red: '38;2;{{ansi.red.sgr}}',
  green: '38;2;{{ansi.green.sgr}}',
  yellow: '38;2;{{ansi.yellow.sgr}}',
  blue: '38;2;{{ansi.blue.sgr}}',
  magenta: '38;2;{{ansi.magenta.sgr}}',
  cyan: '38;2;{{ansi.cyan.sgr}}',
});

const DISABLED = Boolean(process.env.NO_COLOR) || Boolean(process.env.TEST_NO_COLOR);
const FORCED = Boolean(process.env.FORCE_COLOR) && process.env.FORCE_COLOR !== '0';

/** Whether ANSI colour should be emitted; decided once at module load. */
export const ENABLED = !DISABLED && (FORCED || Boolean(process.stdout.isTTY));

/**
 * Wrap text in one ANSI style when colour is enabled.
 *
 * @param {string} name - Style name from `CODES`.
 * @param {string} text - Text to wrap.
 * @returns {string} Styled text, or `text` unchanged.
 */
export function paint(name, text) {
  const code = CODES[name];
  return !ENABLED || !code ? String(text) : `\u001b[${code}m${text}\u001b[0m`;
}

/** @param {string} text - Text to wrap. @returns {string} Bold text. */
export function bold(text) { return paint('bold', text); }
/** @param {string} text - Text to wrap. @returns {string} Dim text. */
export function dim(text) { return paint('dim', text); }
/** @param {string} text - Text to wrap. @returns {string} Red text. */
export function red(text) { return paint('red', text); }
/** @param {string} text - Text to wrap. @returns {string} Green text. */
export function green(text) { return paint('green', text); }
/** @param {string} text - Text to wrap. @returns {string} Yellow text. */
export function yellow(text) { return paint('yellow', text); }
/** @param {string} text - Text to wrap. @returns {string} Blue text. */
export function blue(text) { return paint('blue', text); }
/** @param {string} text - Text to wrap. @returns {string} Magenta text. */
export function magenta(text) { return paint('magenta', text); }
/** @param {string} text - Text to wrap. @returns {string} Cyan text. */
export function cyan(text) { return paint('cyan', text); }

/**
 * Render the interactive verdict legend with one colour per key.
 *
 * @returns {string} Prompt ending in `: ` for `readline.question`.
 */
export function verdict_prompt() {
  return `  ${green('[p]')}ass/${red('[f]')}ail/${yellow('[s]')}kip/`
    + `${magenta('[n]')}ote/${cyan('[r]')}elaunch/${dim('[q]')}uit: `;
}

/**
 * Render the follow-up key hint matching the verdict legend.
 *
 * @returns {string} Hint ending in a newline.
 */
export function verdict_keys() {
  return `  Enter ${green('p')}, ${red('f')}, ${yellow('s')}, ${magenta('n')}, `
    + `${cyan('r')}, or ${dim('q')}.\n`;
}
