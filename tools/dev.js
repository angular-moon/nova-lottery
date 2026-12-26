'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { needsImport } = require('./assets');
const { root, runGodot } = require('./godot');

const source = /\.(gd|gdshader|gdshaderinc|tscn|tres|scn|res)$/i;
const asset = /\.(png|svg|jpe?g|webp|ogg|wav|mp3)$/i;

function dev(engine, { project = root } = {}) {
  // Manage the game itself, not the Windows console wrapper.
  const gui = engine.replace(/_console\.exe$/i, '.exe');
  const controller = new AbortController();
  let child, timer, changed;
  let importAssets = false;

  function stop() {
    controller.abort();
    clearTimeout(timer);
    process.off('SIGINT', stop);
    process.off('SIGTERM', stop);
    if (child && !child.killed) child.kill();
  }

  function restart() {
    timer = null;
    if (child) {
      // Wait for close before binding the same ports or opening another window.
      if (!child.killed) child.kill();
      return;
    }
    if (changed) console.log('NOVA dev: restarting after changes to ' + changed);
    changed = null;
    try {
      // Newly added assets may not be in the release manifest yet.
      if (importAssets || needsImport(project)) {
        runGodot(engine, ['--headless', '--import'], { project });
        importAssets = false;
      }
      child = spawn(gui, ['--path', project], { cwd: project, stdio: 'inherit' });
    } catch (error) {
      console.error('NOVA dev: ' + error.message + ' Waiting for changes.');
      return;
    }
    child.on('error', error => console.error('NOVA dev: ' + error.message));
    child.once('close', () => {
      child = null;
      if (controller.signal.aborted || timer) return;
      if (changed) restart();
      else console.log('NOVA dev: Godot exited. Waiting for changes.');
    });
  }

  function onChange(dir, file) {
    if (!file || controller.signal.aborted || /(^|[\\/])\./.test(file)) return;
    if (asset.test(file)) importAssets = true;
    else if (file !== 'project.godot' && !source.test(file)) return;
    changed = path.join(dir, file);
    clearTimeout(timer);
    timer = setTimeout(restart, 250);
  }

  try {
    // Watch the root shallowly to leave caches, builds and previews alone.
    for (const dir of ['', 'scripts', 'shaders', 'art', 'audio']) {
      const options = { recursive: Boolean(dir), signal: controller.signal };
      const watcher = fs.watch(path.join(project, dir), options, (_, file) => onChange(dir, file));
      watcher.on('error', error => {
        console.error('NOVA dev: ' + error.message);
        process.exitCode = 1;
        stop();
      });
    }
  } catch (error) {
    stop();
    throw error;
  }
  process.once('SIGINT', stop);
  process.once('SIGTERM', stop);
  console.log('NOVA dev: watching project files. Press Ctrl+C to stop.');
  restart();
  return stop;
}

module.exports = { dev };
