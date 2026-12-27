'use strict';

const { spawn, execFileSync } = require('node:child_process');
const { parseArgs } = require('node:util');
const { needsImport } = require('./tools/assets');
const godot = require('./tools/godot');
const { root, findGodot } = godot;

const help = `Usage: node nova.js [command] [options]

  start, run   Open the desktop desk (default), or rebuild web/mobile if needed and serve
  dev          Watch project files and restart Godot on changes
  demo         Play the sample show
  check        Import assets and check the main script
  version      Show the next available release version or check a proposed tag
  test         Run desktop tests by default, or test a selected edition
  serve        Serve a built web or mobile edition (loopback by default)
  build        Package for this computer's OS by default
  package      Alias for build
  help         Show this help

  node nova.js build [windows|linux|macos|desktop|web|mobile|android|all] [--fetch-template]
  node nova.js build --target linux
  node nova.js version [tag]
  node nova.js start web [--fetch-template]
  node nova.js start mobile [--host <private IPv4>] [--fetch-template]
  node nova.js start mobile --addresses
  node nova.js serve web
  node nova.js serve mobile [--host <private IPv4> | --addresses]
  node nova.js test [desktop|web|mobile|android|all] [--with-display]
  node nova.js test [desktop] --with-display --group core|fanren

Windows and Linux target x64. macOS targets Intel and Apple Silicon.
desktop builds the three desktop editions. all builds all six editions.
Android APK builds require JDK 17 and Android SDK 36. See tools/android/README.md.
Only selected releases are replaced. Templates and web fonts are cached in build/.cache.
Browser tests need Chrome and playwright-core. Mobile tests also need WebKit.
--with-display adds window and stage tests, including Android UI on the build host.
--group splits desktop tests into core (including headless tests) and fanren (theme only).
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
      group: { type: 'string' },
      'fetch-template': { type: 'boolean' },
      target: { type: 'string' },
      platform: { type: 'string' },
      host: { type: 'string' },
      addresses: { type: 'boolean' },
    },
  });
  const command = values.help ? 'help' : (positionals[0] ?? 'start').toLowerCase();
  if (command === 'help') return { command, values };
  const building = command === 'build' || command === 'package';
  const edition = positionals[1]?.toLowerCase();
  const browserStart = ['start', 'run'].includes(command) && edition !== undefined;
  const serving = command === 'serve' || browserStart;
  const browserTest = command === 'test' && ['web', 'mobile'].includes(edition);
  const allowed = new Set(serving || browserTest || command === 'version' ? [] : ['console']);
  if (browserStart && !values.addresses) {
    allowed.add('console');
    allowed.add('fetch-template');
  }
  if (serving && edition === 'mobile') {
    allowed.add('host');
    allowed.add('addresses');
  }
  if (building) for (const name of ['target', 'platform', 'fetch-template']) allowed.add(name);
  if (command === 'test' && !browserTest) allowed.add('with-display');
  if (command === 'test' && (edition === undefined || edition === 'desktop')) allowed.add('group');
  const seen = new Set();
  for (const token of tokens) {
    if (token.kind !== 'option') continue;
    if (!allowed.has(token.name)) throw new Error('--' + token.name + ' is not valid for ' + command);
    if (seen.has(token.name)) throw new Error('Repeated option: --' + token.name);
    if (token.value === '') throw new Error('Empty option: --' + token.name);
    seen.add(token.name);
  }
  if (command === 'version') {
    const tag = positionals[1];
    if (positionals.length > 2 || tag?.trim() === '') throw Error('Use version [tag].');
    return { command, values, tag };
  }
  if (serving) {
    if (positionals.length !== 2 || !['web', 'mobile'].includes(edition)) throw Error('Use serve web or serve mobile.');
    if (values.host && values.addresses) throw Error('Choose --host or --addresses.');
    return { command: 'serve', values, edition, autoBuild: browserStart };
  }
  if (command === 'test') {
    if (positionals.length > 2 || (edition !== undefined && !['desktop', 'web', 'mobile', 'android', 'all'].includes(edition))) {
      throw Error('Use test desktop, web, mobile, android or all.');
    }
    if (values.group && (!values['with-display'] || !['core', 'fanren'].includes(values.group))) {
      throw Error('Use test --with-display --group core or --group fanren.');
    }
    return { command, values, edition: edition ?? 'desktop' };
  }
  const targets = [positionals[1], values.target, values.platform].filter(value => value !== undefined);
  if (building) {
    if (targets.length > 1 || positionals.length > 2) throw new Error('Specify one build target or use all.');
    return { command, values, targets: require('./tools/build').selectTargets(targets[0]) };
  }
  if (targets.length || !['start', 'run', 'dev', 'demo', 'check'].includes(command)) {
    throw new Error('Unknown command: ' + positionals.join(' ') + '\n' + help);
  }
  return { command, values };
}

function launch(engine, demo) {
  if (needsImport(root)) godot.runGodot(engine, ['--headless', '--import']);
  const gui = engine.replace(/_console\.exe$/i, '.exe');
  const args = ['--path', root];
  if (demo) args.push('--', '--demo');
  const child = spawn(gui, args, { cwd: root, detached: true, stdio: 'ignore' });
  child.on('error', fail);
  child.unref();
}

function browserTests(edition) {
  const run = (target, ...args) => execFileSync(process.execPath, ['tools/' + target + '/smoke.js', ...args],
    { cwd: root, stdio: 'inherit', windowsHide: true, timeout: target === 'mobile' && process.env.GITHUB_ACTIONS ? 1200000 : 600000 });
  if (edition === 'web' || edition === 'all') run('web', 'chrome');
  if (edition === 'mobile' || edition === 'all') {
    for (const engine of ['webkit', 'chrome']) {
      run('mobile', engine);
      run('mobile', engine, '--practice');
    }
  }
}

async function main(args) {
  const { command, values, targets, edition, autoBuild, tag } = parseCommand(args);
  if (command === 'help') return console.log(help);
  if (command === 'version') return require('./tools/release-version').run(tag);

  if (command === 'serve') {
    const service = edition === 'web' ? require('./tools/web/serve') : require('./tools/mobile/serve.cjs');
    if (values.addresses) return console.log(service.addresses().join('\n'));
    if (autoBuild) {
      const { needsBrowserBuild, buildReleases } = require('./tools/build');
      if (needsBrowserBuild(edition)) {
        console.log('NOVA: ' + edition + ' build missing or out of date. Rebuilding...');
        const engine = findGodot(values.console ?? process.env.GODOT_CONSOLE);
        await buildReleases(engine, [edition], values['fetch-template']);
      } else {
        console.log('NOVA: ' + edition + ' build is up to date.');
      }
    }
    const server = edition === 'web' ? service.serve() : service.serve(8766, values.host);
    server.on('error', fail);
    return;
  }
  if (command === 'test' && ['web', 'mobile'].includes(edition)) return browserTests(edition);
  const engine = findGodot(values.console ?? process.env.GODOT_CONSOLE);
  if (command === 'test' && ['android', 'all'].includes(edition)) {
    await require('./tools/build').testAndroid(engine, values['with-display']);
    if (edition === 'android') return;
  }
  if (command === 'dev') return require('./tools/dev').dev(engine);
  if (['start', 'run', 'demo'].includes(command)) return launch(engine, command === 'demo');
  if (targets) {
    return require('./tools/build').buildReleases(engine, targets, values['fetch-template']);
  }

  godot.runGodot(engine, ['--headless', '--import']);
  godot.runGodot(engine, ['--headless', '--check-only', '--script', 'res://scripts/app.gd']);
  if (command !== 'test') return;
  function runTests(names, options) {
    for (const name of names) {
      // Bound software rasterization cost without changing the logical canvas.
      const size = process.env.GITHUB_ACTIONS && ['onsite', 'flow', 'stage_assets', 'round_save'].includes(name)
        ? ['--resolution', '640x360'] : [];
      godot.runGodot(engine, [...options, ...size, '--script', 'res://tests/' + name + '.gd'], { test: name });
    }
  }
  const windowOptions = ['--audio-driver', 'Dummy', '--fixed-fps', '24', '--quit-after', '3600'];
  if (values.group !== 'fanren') {
    runTests(['event_files', 'event_store', 'event_session', 'pair_qr', 'phone_server', 'music', 'sound'],
      ['--headless', '--quit-after', '120']);
    if (values['with-display']) {
      runTests(['layout', 'projection', 'onsite', 'flow', 'stage_assets', 'quality', 'round_save'], windowOptions);
    }
  }
  if (values['with-display'] && values.group !== 'core') runTests(['fanren'], windowOptions);
  if (edition === 'all') browserTests(edition);
}

function fail(error) {
  console.error('NOVA: ' + error.message);
  process.exitCode = 1;
}

function cli(args) {
  return main(args).catch(fail);
}

module.exports = { cli, parseCommand };
if (require.main === module) cli(process.argv.slice(2));
