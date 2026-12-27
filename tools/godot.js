'use strict';

const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const childProcess = require('node:child_process');

const root = path.resolve(__dirname, '..');
const build = path.join(root, 'build');
const temp = path.join(root, '.tmp');
const logs = path.join(temp, 'logs');
const windows = process.platform === 'win32';

function ensureDirectory(dir) {
  fs.mkdirSync(dir, { recursive: true });
  if (!fs.lstatSync(dir).isDirectory()) throw new Error('Refusing linked directory: ' + dir);
}

function executable(file) {
  try {
    fs.accessSync(file, fs.constants.X_OK);
    return fs.statSync(file).isFile();
  } catch {
    return false;
  }
}

function* candidates(requested) {
  const dirs = (process.env.PATH || '').split(path.delimiter).filter(Boolean)
    .map(dir => windows ? dir.replace(/^"|"$/g, '') : dir);
  if (requested) {
    const name = windows && !/\.exe$/i.test(requested) ? requested + '.exe' : requested;
    if (path.basename(name) !== name) yield path.resolve(name);
    else for (const dir of [...dirs, root]) yield path.join(dir, name);
    return;
  }

  for (const name of windows ? ['godot_console.exe', 'godot.exe'] : ['godot4', 'godot']) {
    for (const dir of dirs) yield path.join(dir, name);
  }
  if (windows) {
    const bases = new Set([process.env.LOCALAPPDATA, path.join(os.homedir(), 'AppData', 'Local')]);
    for (const base of bases) {
      if (!base) continue;
      const packages = path.join(base, 'Microsoft', 'WinGet', 'Packages');
      if (!fs.existsSync(packages)) continue;
      for (const name of fs.readdirSync(packages)) {
        if (name.startsWith('GodotEngine.GodotEngine_')) {
          yield path.join(packages, name, 'Godot_v4.8-stable_win64_console.exe');
        }
      }
    }
  } else if (process.platform === 'darwin') {
    for (const dir of ['/Applications', path.join(os.homedir(), 'Applications'), root]) {
      yield path.join(dir, 'Godot.app', 'Contents', 'MacOS', 'Godot');
    }
  }
  const pattern = windows ? /^godot.*_console\.exe$/i : /^godot(?:4|_v4.*_linux\.\w+)?$/i;
  for (const name of fs.readdirSync(root)) {
    if (pattern.test(name)) yield path.join(root, name);
  }
}

function findGodot(requested) {
  for (const candidate of candidates(requested)) {
    if (!executable(candidate)) continue;
    // Unix launchers such as Snap dispatch by the name of the symlink.
    if (!windows) return path.resolve(candidate);
    const file = fs.realpathSync(candidate);
    if (!/_console\.exe$/i.test(file)) {
      const sibling = file.replace(/\.exe$/i, '_console.exe');
      if (executable(sibling)) return sibling;
    }
    return file;
  }
  throw new Error('Godot not found' + (requested ? ': ' + requested : '') +
    '. Set GODOT_CONSOLE or use --console <path> to select Godot 4.8.');
}

// Console output may also be mirrored in the log. Each copy must agree.
function completed(test, ...sources) {
  const expected = 'NOVA_TEST_DONE ' + test;
  let found = false;
  for (const source of sources) {
    const lines = source.split(/\r?\n/).filter(line => line.startsWith('NOVA_TEST_DONE '));
    if (lines.length > 1 || (lines.length && lines[0] !== expected)) return false;
    if (lines.length) found = true;
  }
  return found;
}

function runGodot(engine, args, { project = root, log = path.join(logs, 'godot.log'), test = '', smoke = false, env = process.env } = {}) {
  ensureDirectory(temp);
  ensureDirectory(logs);
  // A failed launch must never reuse a previous test's completion or export log.
  fs.rmSync(log, { force: true });
  const options = smoke ? [] : ['--path', project];
  const result = childProcess.spawnSync(engine, [...options, '--log-file', log, ...args], {
    cwd: project, env, windowsHide: true, encoding: 'utf8', maxBuffer: 16 * 1024 * 1024,
    timeout: smoke || (test && args.includes('--headless')) ? 180000 : 600000,
  });
  if (result.error?.code === 'ETIMEDOUT') throw new Error('Godot timed out: ' + (test || args.join(' ')) + ' (see ' + log + ')');
  if (result.error) throw result.error;
  const output = result.stdout + result.stderr;
  const logged = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '';
  const transcript = output + '\n' + logged;
  // Assertions can abort a script without setting the Godot process exit code.
  const unfinished = test && !completed(test, output, logged);
  const failed = result.status !== 0 || /ERROR:/i.test(transcript) || unfinished || (project !== root && !logged) ||
    (smoke && !logged.includes('Godot Engine'));
  if (project === root || failed) process.stdout.write(output || logged);
  if (failed) throw new Error((unfinished ? 'Incomplete Godot test: ' + test : 'Godot failed: ' + args.join(' ')) + ' (see ' + log + ')');
}

module.exports = { root, build, temp, logs, ensureDirectory, findGodot, runGodot };
