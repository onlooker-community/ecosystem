import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import { ensureMachineId } from '../../scripts/lib/onlooker-event.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const EMITTER = resolve(HERE, '..', '..', 'scripts', 'lib', 'onlooker-event.mjs');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

function freshDir() {
  return mkdtempSync(join(tmpdir(), 'machine-id-'));
}

// One child process that waits for a shared start instant, then asks for the
// machine id. Lining the starts up is what lets several of them meet the
// missing file at once, the way compass's five parallel evaluators do.
function racer(onlookerDir, startAt) {
  const script = `
    import { ensureMachineId } from ${JSON.stringify(EMITTER)};
    while (Date.now() < ${startAt}) {}
    process.stdout.write(ensureMachineId(${JSON.stringify(onlookerDir)}));
  `;
  return new Promise((done, fail) => {
    const child = spawn(process.execPath, ['--input-type=module', '-e', script]);
    let out = '';
    child.stdout.on('data', (d) => {
      out += d;
    });
    child.on('error', fail);
    child.on('close', (code) => (code === 0 ? done(out) : fail(new Error(`racer exited ${code}`))));
  });
}

describe('ensureMachineId', () => {
  it('creates a uuid when the file is missing', () => {
    const dir = freshDir();
    const id = ensureMachineId(dir);
    assert.match(id, UUID);
    assert.equal(readFileSync(join(dir, 'machine_id'), 'utf8').trim(), id);
  });

  it('returns an existing id unchanged', () => {
    const dir = freshDir();
    const id = '11111111-2222-4333-8444-555555555555';
    writeFileSync(join(dir, 'machine_id'), `${id}\n`);
    assert.equal(ensureMachineId(dir), id);
  });

  // An empty file is what a reader saw while another process's writeFileSync
  // had truncated the file and not yet written it. Returning '' put an event
  // with machine_id "" on the bus, which the schema rejects.
  it('never returns an empty id from an empty file, and repairs it', () => {
    const dir = freshDir();
    writeFileSync(join(dir, 'machine_id'), '');
    const id = ensureMachineId(dir);
    assert.match(id, UUID);
    assert.equal(readFileSync(join(dir, 'machine_id'), 'utf8').trim(), id);
  });

  it('replaces a file that does not hold a uuid', () => {
    const dir = freshDir();
    writeFileSync(join(dir, 'machine_id'), 'not-a-uuid\n');
    const id = ensureMachineId(dir);
    assert.match(id, UUID);
    assert.equal(readFileSync(join(dir, 'machine_id'), 'utf8').trim(), id);
  });

  it('gives every concurrent first caller the same valid id', async () => {
    for (let round = 0; round < 5; round += 1) {
      const dir = freshDir();
      const startAt = Date.now() + 400;
      const ids = await Promise.all(Array.from({ length: 12 }, () => racer(dir, startAt)));
      for (const id of ids) assert.match(id, UUID, `round ${round}: got ${JSON.stringify(id)}`);
      assert.equal(new Set(ids).size, 1, `round ${round}: callers disagreed: ${[...new Set(ids)].join(', ')}`);
      assert.equal(readFileSync(join(dir, 'machine_id'), 'utf8').trim(), ids[0]);
    }
  });
});
