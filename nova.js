'use strict';

const { spawn } = require('node:child_process');
const { parseArgs } = require('node:util');
const { needsImport } = require('./tools/assets');
const { root, findGodot, runGodot } = require('./tools/godot');

const help = `Usage: node nova.js [command] [options]

  start, run   Open the activity desk (default)
  dev          Watch project files and restart Godot on changes
  demo         Play the sample show
  check        Import assets and check the main script
  test         Run headless tests. Add --with-display for window and stage tests
  build        Package for this computer's OS by default
  package      Alias for build
  help         Show this help

  node nova.js build [windows|linux|macos|all] [--fetch-template]
  node nova.js build --target linux

Windows and Linux target x64. macOS targets Intel and Apple Silicon.
Successful builds replace all previous release folders and ZIPs. Use all to keep all platforms.
The template cache in build/.cache is preserved.
Use --console <path> or GODOT_CONSOLE to select Godot 4.8.`;

function parseCommand(args) {
  const legacy = new Map([
    ['-console', '--console'], ['-withdisplay', '--with-display'], ['-fetchtemplate', '--fetch-template'],
  ]);
  const { values, positionals, tokens } = parseArgs({
    args: args.map(arg => legacy.get(arg.toLowerCase()) ?? arg),
    allowPositionals: true,
    tokens: true,
    options: {
      help: { type: 'boolean', short: 'h' },
      console: { type: 'string' },
      'with-display': { type: 'boolean' },
      'fetch-template': { type: 'boolean' },
      target: { type: 'string' },
      platform: { type: 'string' },
    },
  });
  const command = values.help ? 'help' : (positionals[0] ?? 'start').toLowerCase();
  if (command === 'help') return { command, values };
  const building = command === 'build' || command === 'package';
  const allowed = new Set(['console']);
  if (building) for (const name of ['target', 'platform', 'fetch-template']) allowed.add(name);
  if (command === 'test') allowed.add('with-display');
  const seen = new Set();
  for (const token of tokens) {
    if (token.kind !== 'option') continue;
    if (!allowed.has(token.name)) throw new Error('--' + token.name + ' is not valid for ' + command);
    if (seen.has(token.name)) throw new Error('Repeated option: --' + token.name);
    if (token.value === '') throw new Error('Empty option: --' + token.name);
    seen.add(token.name);
  }
  const targets = [positionals[1], values.target, values.platform].filter(value => value !== undefined);
  if (building) {
    if (targets.length > 1 || positionals.length > 2) throw new Error('Specify one build target or use all.');
    return { command, values, targets: require('./tools/build').selectTargets(targets[0]) };
  }
  if (targets.length || !['start', 'run', 'dev', 'demo', 'check', 'test'].includes(command)) {
    throw new Error('Unknown command: ' + positionals.join(' ') + '\n' + help);
  }
  return { command, values };
}

function launch(engine, demo) {
  if (needsImport(root)) runGodot(engine, ['--headless', '--import']);
  const gui = engine.replace(/_console\.exe$/i, '.exe');
  const args = ['--path', root];
  if (demo) args.push('--', '--demo');
  const child = spawn(gui, args, { cwd: root, detached: true, stdio: 'ignore' });
  child.on('error', fail);
  child.unref();
}

async function main() {
  const { command, values, targets } = parseCommand(process.argv.slice(2));
  if (command === 'help') return console.log(help);

  const engine = findGodot(values.console ?? process.env.GODOT_CONSOLE);
  if (command === 'dev') return require('./tools/dev').dev(engine);
  if (['start', 'run', 'demo'].includes(command)) return launch(engine, command === 'demo');
  if (targets) {
    return require('./tools/build').buildReleases(engine, targets, values['fetch-template']);
  }

  runGodot(engine, ['--headless', '--import']);
  runGodot(engine, ['--headless', '--check-only', '--script', 'res://scripts/app.gd']);
  if (command !== 'test') return;
  function runTests(names, options) {
    for (const name of names) {
      runGodot(engine, [...options, '--script', 'res://tests/' + name + '.gd'], { test: name });
    }
  }
  runTests(['event_files', 'event_store', 'event_session', 'pair_qr', 'phone_server', 'music', 'sound'],
    ['--headless', '--quit-after', '120']);
  if (values['with-display']) {
    runTests(['layout', 'projection', 'onsite', 'flow', 'stage_assets', 'quality', 'round_save'],
      ['--audio-driver', 'Dummy', '--fixed-fps', '24', '--quit-after', '3600']);
  }
}

function fail(error) {
  console.error('NOVA: ' + error.message);
  process.exitCode = 1;
}

main().catch(fail);
