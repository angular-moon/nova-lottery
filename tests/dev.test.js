'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const { EventEmitter } = require('node:events');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { setTimeout: delay } = require('node:timers/promises');

test('dev is a CLI command and respects the selected Godot executable', () => {
  const script = path.resolve(__dirname, '../nova.js');
  const result = childProcess.spawnSync(process.execPath, [script, 'dev', '--console', 'missing-godot'], {
    encoding: 'utf8', timeout: 5000,
  });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Godot not found: missing-godot/);
});

test('dev coalesces saves, serializes restarts and recovers after a closed window or failed import', async t => {
  const project = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-dev-'));
  const write = name => fs.appendFileSync(path.join(project, name), 'test');
  const events = [];
  async function expectEvents(...expected) {
    for (let i = 0; i < 200 && events.length < expected.length; i++) await delay(25);
    assert.deepEqual(events.splice(0), expected);
  }

  t.mock.method(require('../tools/assets'), 'needsImport', () => false);
  const importGodot = t.mock.method(require('../tools/godot'), 'runGodot', (engine, args) => {
    events.push(args.join(' '));
  });
  const spawn = t.mock.method(childProcess, 'spawn', (engine, args) => {
    events.push([engine, ...args]);
    const child = new EventEmitter();
    child.exitCode = child.signalCode = null;
    child.kill = (signal = 'SIGTERM') => {
      child.killed = true;
      events.push('kill');
      setImmediate(() => {
        child.signalCode = signal;
        child.emit('exit', null, signal);
        events.push('close');
        child.emit('close', null, signal);
      });
      return true;
    };
    return child;
  });

  let stop;
  t.after(async () => {
    if (stop) await stop();
    fs.rmSync(project, { recursive: true, force: true });
  });
  for (const dir of ['scripts', 'shaders', 'art', 'audio/sfx', 'audio/.originals', '.godot', 'build']) {
    fs.mkdirSync(path.join(project, dir), { recursive: true });
  }
  write('project.godot');
  write('scripts/app.gd');
  const { dev } = require('../tools/dev');
  const launch = ['godot.exe', '--path', project];
  stop = dev('godot_console.exe', { project });
  await expectEvents(launch);

  for (const file of [
    '.godot/cache.tres', 'build/stage.tscn', 'scripts/app.gd.uid', 'art/nova.svg.import', 'audio/.originals/song.ogg',
  ]) write(file);
  await delay(600);
  assert.deepEqual(events, []);

  write('scripts/app.gd');
  await delay(50);
  write('scripts/app.gd');
  await expectEvents('kill', 'close', launch);
  await delay(600);
  assert.deepEqual(events, []);

  write('shaders/helix.gdshaderinc');
  await expectEvents('kill', 'close', launch);

  write('audio/sfx/new.ogg');
  write('stage.tscn');
  await expectEvents('kill', 'close', '--headless --import', launch);

  spawn.mock.calls.at(-1).result.emit('close', 0, null);
  await delay(400);
  assert.deepEqual(events, []);
  write('project.godot');
  await expectEvents(launch);

  importGodot.mock.mockImplementationOnce(() => { throw new Error('bad import'); });
  const error = t.mock.method(console, 'error', () => events.push('error'));
  write('art/new.png');
  await expectEvents('kill', 'close', 'error');
  assert.match(error.mock.calls[0].arguments[0], /bad import/);
  error.mock.restore();
  write('stage.tscn');
  await expectEvents('--headless --import', launch);

  write('project.godot');
  await delay(50);
  await stop();
  stop = null;
  await expectEvents('kill', 'close');
  await delay(400);
  assert.deepEqual(events, []);
});
