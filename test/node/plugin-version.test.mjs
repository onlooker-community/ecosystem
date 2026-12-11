import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { validate } from '@onlooker-community/schema';
import { buildCanonicalEvent } from '../../scripts/lib/onlooker-event.mjs';

// ONL-331. The emitter stamps plugin_version from the hook's own plugin root.
// Each test points at a fresh root: the emitter caches a manifest per root for
// the life of the process, which is the behavior under test, not a hazard.

const roots = [];

/** A plugin root holding `manifest` as its plugin.json; a string is written as-is. */
function pluginRoot(manifest) {
  const root = mkdtempSync(join(tmpdir(), 'onlooker-plugin-root-'));
  roots.push(root);
  if (manifest !== undefined) {
    mkdirSync(join(root, '.claude-plugin'));
    writeManifest(root, manifest);
  }
  return root;
}

function writeManifest(root, manifest) {
  writeFileSync(
    join(root, '.claude-plugin', 'plugin.json'),
    typeof manifest === 'string' ? manifest : JSON.stringify(manifest),
  );
}

/** Builds one event as `plugin` with CLAUDE_PLUGIN_ROOT set to `root`, then restores it. */
function emitAs(plugin, root) {
  const before = process.env.CLAUDE_PLUGIN_ROOT;
  if (root === undefined) delete process.env.CLAUDE_PLUGIN_ROOT;
  else process.env.CLAUDE_PLUGIN_ROOT = root;
  const onlookerDir = mkdtempSync(join(tmpdir(), 'onlooker-version-dir-'));
  roots.push(onlookerDir);
  try {
    return buildCanonicalEvent({
      onlookerDir,
      plugin,
      session_id: 'plugin-version-test',
      event_type: 'tool.file.read',
      payload: { path: '/a', read_mode: 'full' },
    });
  } finally {
    if (before === undefined) delete process.env.CLAUDE_PLUGIN_ROOT;
    else process.env.CLAUDE_PLUGIN_ROOT = before;
  }
}

after(() => {
  for (const dir of roots) rmSync(dir, { recursive: true, force: true });
});

test('stamps the version from the hook plugin manifest, and the schema accepts it', () => {
  const event = emitAs('curator', pluginRoot({ name: 'curator', version: '0.8.7' }));
  assert.equal(event.plugin_version, '0.8.7');
  assert.equal(validate(event).valid, true);
});

test('leaves it out when CLAUDE_PLUGIN_ROOT is unset', () => {
  assert.equal('plugin_version' in emitAs('curator', undefined), false);
});

for (const [label, manifest] of [
  ['the manifest is missing', undefined],
  ['the manifest is not JSON', '{'],
  ['the version is not a string', { name: 'curator', version: 87 }],
  ['the version has the wrong shape', { name: 'curator', version: '0.8 beta' }],
  ['the version is empty', { name: 'curator', version: '' }],
  // The emitter file is shared: ecosystem's own hooks emit as "onlooker" from
  // a root named "ecosystem", and must not claim ecosystem's version.
  ['the manifest names another plugin', { name: 'ecosystem', version: '0.89.5' }],
]) {
  test(`leaves it out when ${label}, and still builds the event`, () => {
    const event = emitAs('curator', pluginRoot(manifest));
    assert.equal('plugin_version' in event, false);
    assert.equal(event.event_type, 'tool.file.read');
  });
}

test("reads a root's manifest once per process", () => {
  const root = pluginRoot({ name: 'curator', version: '0.8.7' });
  assert.equal(emitAs('curator', root).plugin_version, '0.8.7');
  writeManifest(root, { name: 'curator', version: '0.8.8' });
  assert.equal(emitAs('curator', root).plugin_version, '0.8.7');
});
