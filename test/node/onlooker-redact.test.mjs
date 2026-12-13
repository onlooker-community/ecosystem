// The emitter redacts every payload string before an event reaches the log
// (ONL-348). It reads the same pattern table as the python lib that lineage,
// historian and customs use, so these tests hold the two to the same output.
//
// Fixture secrets are built by concatenation, as onlooker-secret-patterns.bats
// does, so no token-shaped literal sits whole in this file.

import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, '..', '..');
const LIB = join(REPO_ROOT, 'scripts', 'lib');

const { loadSecretPatterns, redactString, redactPayload } = await import(
  pathToFileURL(join(LIB, 'onlooker-redact.mjs')).href
);
const { buildCanonicalEvent, mapHookInputToCanonical } = await import(
  pathToFileURL(join(LIB, 'onlooker-event.mjs')).href
);

const PLACEHOLDER = '[REDACTED:secret]';
const BEARER = 'Bearer ' + 'h'.repeat(24);

// Mirrors _shape_samples in onlooker-secret-patterns.bats.
const SHAPES = [
  'AKIA' + '0123456789ABCDEF',
  'ghp' + '_' + 'a'.repeat(24),
  'gho' + '_' + 'b'.repeat(24),
  'ghs' + '_' + 'c'.repeat(24),
  'ghu' + '_' + 'd'.repeat(24),
  'ghr' + '_' + 'e'.repeat(24),
  'sk-' + 'ant-' + 'f'.repeat(22),
  'sk-' + 'g'.repeat(24),
  BEARER,
  'API_KEY=' + 'i'.repeat(16),
  '"api_key": "' + 'j'.repeat(16) + '"',
];

function pythonRedact(strings) {
  const run = spawnSync(
    'bash',
    [
      '-c',
      'source "$1"; onlooker_redact_secrets "$2"',
      '_',
      join(LIB, 'onlooker-secret-patterns.sh'),
      JSON.stringify(strings),
    ],
    { encoding: 'utf8' },
  );
  assert.equal(run.status, 0, run.stderr);
  return JSON.parse(run.stdout).map(({ redacted, count }) => ({ text: redacted, count }));
}

describe('redactString', () => {
  const patterns = loadSecretPatterns();

  it('matches the python lib on every shape, plus prose and mixed lines', () => {
    const corpus = [
      ...SHAPES,
      'just some prose about keys',
      'A_TOKEN=plainvalue B_TOKEN=' + PLACEHOLDER,
      'export API_KEY=' + 'k'.repeat(16) + ' && curl -H "Authorization: ' + BEARER + '"',
      // Python folds these under IGNORECASE: U+017F long s, U+212A Kelvin sign.
      'ſecret=abcdef',
      'TOKEN=abcdef',
      // Names longer than the 64-character bound on either side of the keyword.
      `${'x'.repeat(70)}_KEY=abcdef`,
      `MY_TOKEN_${'y'.repeat(70)}=abcdef`,
    ];
    const js = corpus.map((s) => redactString(s, patterns));
    assert.deepStrictEqual(js, pythonRedact(corpus));
  });

  it('redacts long unbroken input in well under a second', () => {
    // The KV pattern used to retry from every position and backtrack through
    // the whole run of word characters each time: 'KEY' x 1000 took 1.3s here
    // and 38s in python, on the path every hook's event takes.
    for (const s of ['a'.repeat(60000), 'KEY'.repeat(5000), 'x_KEY'.repeat(4000), `${'KEY'.repeat(5000)}=v`]) {
      const start = performance.now();
      redactString(s, patterns);
      assert.ok(performance.now() - start < 250, `${s.slice(0, 12)}… took ${performance.now() - start}ms`);
    }
  });

  it('redacts every shape', () => {
    for (const shape of SHAPES) {
      const { text, count } = redactString(shape, patterns);
      assert.ok(text.includes(PLACEHOLDER), shape);
      assert.ok(count >= 1, shape);
    }
  });

  it('is idempotent: a second pass changes nothing and counts zero', () => {
    for (const shape of SHAPES) {
      const once = redactString(shape, patterns);
      const twice = redactString(once.text, patterns);
      assert.deepStrictEqual(twice, { text: once.text, count: 0 }, shape);
    }
  });

  it('counts a line mixing a new and an already-redacted pair once', () => {
    const { text, count } = redactString('A_TOKEN=plainvalue B_TOKEN=' + PLACEHOLDER, patterns);
    assert.equal(count, 1);
    assert.equal(text, `A_TOKEN=${PLACEHOLDER} B_TOKEN=${PLACEHOLDER}`);
  });

  it('keeps a URL a valid URI by encoding the placeholder', () => {
    const { text, count } = redactString('https://api.example.com/v1?api_key=' + 'a'.repeat(20), patterns);
    assert.equal(count, 1);
    assert.ok(text.includes(encodeURIComponent(PLACEHOLDER)), text);
    assert.ok(!text.includes(PLACEHOLDER), text);
    assert.doesNotThrow(() => new URL(text));
  });

  it('treats scheme-like strings without :// as text, not URLs', () => {
    for (const s of ['node:fs MY_TOKEN=' + 'x'.repeat(12), 'npm:test API_KEY=' + 'y'.repeat(12)]) {
      const { text } = redactString(s, patterns);
      assert.ok(text.includes(PLACEHOLDER), text);
    }
  });
});

describe('redactPayload', () => {
  it('redacts nested strings and leaves non-strings and keys alone', () => {
    const input = { a: 'MY_KEY=' + 'x'.repeat(12), b: [{ c: BEARER }], n: 3, t: true, z: null };
    const { payload, count } = redactPayload(input);
    assert.equal(count, 2);
    assert.equal(payload.a, 'MY_KEY=' + PLACEHOLDER);
    assert.equal(payload.b[0].c, PLACEHOLDER);
    assert.equal(payload.n, 3);
    assert.equal(payload.t, true);
    assert.equal(payload.z, null);
    assert.deepStrictEqual(Object.keys(payload), Object.keys(input));
    assert.equal(input.a, 'MY_KEY=' + 'x'.repeat(12), 'input is not mutated');
  });
});

describe('loadSecretPatterns', () => {
  it('throws on a missing pattern file', () => {
    assert.throws(() => loadSecretPatterns(join(mkdtempSync(join(tmpdir(), 'redact-')), 'nope.json')));
  });

  it('finds the table beside the emitter, which is what ships', () => {
    // A missing table drops every event (ADR-007), so its absence has to fail
    // the build rather than a user's session.
    assert.ok(existsSync(join(LIB, 'onlooker-secret-patterns.json')));
    assert.ok(existsSync(join(LIB, 'onlooker-redact.mjs')));
  });
});

describe('summaries cut to a length', () => {
  it('leave no fragment of a token that straddles the cut', () => {
    // output_summary is cut at 1000 characters. Cutting first and redacting
    // after left the head of a token too short for its pattern to match.
    const head = `ghp_${'a'.repeat(24)}`;
    const description = `${'x'.repeat(990)} ${head}`;
    const mapped = mapHookInputToCanonical(
      {
        hook_event_name: 'PostToolUse',
        tool_name: 'Agent',
        session_id: 's-cut',
        tool_input: { description },
        tool_response: { success: true },
      },
      { onlookerDir: mkdtempSync(join(tmpdir(), 'redact-cut-')), plugin: 'onlooker' },
    );
    const summary = mapped.event.payload.output_summary;
    assert.ok(!summary.includes('ghp_'), summary.slice(-40));
    assert.ok(!summary.includes('aaaa'), summary.slice(-40));
  });
});

describe('buildCanonicalEvent', () => {
  const onlookerDir = mkdtempSync(join(tmpdir(), 'redact-event-'));
  const base = { onlookerDir, plugin: 'onlooker', session_id: 's-redact' };

  it('sets redacted only when something changed', () => {
    const dirty = buildCanonicalEvent({
      ...base,
      event_type: 'tool.shell.exec',
      payload: { command: `curl -H "Authorization: ${BEARER}" x`, exit_code: 0 },
    });
    assert.equal(dirty.redacted, true);
    assert.ok(!JSON.stringify(dirty).includes('h'.repeat(24)));

    const clean = buildCanonicalEvent({
      ...base,
      event_type: 'tool.shell.exec',
      payload: { command: 'ls', exit_code: 0 },
    });
    assert.equal(clean.redacted, false);
    assert.equal(clean.payload.command, 'ls');
  });

  it('keeps a redacted web fetch event schema-valid', async () => {
    const event = buildCanonicalEvent({
      ...base,
      event_type: 'tool.web.fetch',
      payload: { url: 'https://api.example.com/v1?api_key=' + 'a'.repeat(20) },
    });
    assert.equal(event.redacted, true);
    const schema = await import('@onlooker-community/schema');
    const result = schema.validate(event);
    assert.ok(result.valid, JSON.stringify(result.errors));
  });
});
