#!/usr/bin/env node

const fs = require('node:fs');
const path = require('node:path');
const { spawn, execFileSync } = require('node:child_process');

const skillDir = __dirname;
const nodeModules = path.join(skillDir, 'node_modules');
const tmpDepsDir = '/tmp/pw-skill-deps';
const tmpNodeModules = path.join(tmpDepsDir, 'node_modules');

function ensurePlaywright() {
  const searchPaths = [skillDir, tmpDepsDir];
  try {
    require.resolve('playwright', { paths: searchPaths });
  } catch {
    console.error('[playwright-skill] Installing playwright runtime cleanly into /tmp/pw-skill-deps...');
    fs.mkdirSync(tmpDepsDir, { recursive: true });
    const siblingNpm = path.join(path.dirname(process.execPath), process.platform === 'win32' ? 'npm.cmd' : 'npm');
    const npmBin = fs.existsSync(siblingNpm) ? siblingNpm : 'npm';
    try {
      execFileSync(npmBin, ['--prefix', tmpDepsDir, 'install', '--no-save', '--no-audit', '--no-fund', 'playwright'], {
        stdio: 'inherit',
        env: {
          ...process.env,
          PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD: '1',
          TMPDIR: '/tmp',
          npm_config_cache: '/tmp/npm-cache',
        },
      });
      if (!fs.existsSync(nodeModules) && fs.existsSync(tmpNodeModules)) {
        try { fs.symlinkSync(tmpNodeModules, nodeModules, 'dir'); } catch {}
      }
      require.resolve('playwright', { paths: searchPaths });
    } catch (err) {
      console.error('Playwright auto-setup failed:', err?.message || err);
      process.exit(1);
    }
  }
}

function saveScript(file) {
  const directory = process.env.PW_SCRIPT_DIR;
  if (!directory || !file) return;

  const targetDir = path.resolve(directory);
  fs.mkdirSync(targetDir, { recursive: true });
  const name = path.basename(file);
  let target = path.join(targetDir, name);
  if (fs.existsSync(target)) {
    const extension = path.extname(name);
    const stem = path.basename(name, extension);
    target = path.join(targetDir, `${stem}-${Date.now()}${extension}`);
  }
  fs.copyFileSync(file, target);
  console.log(`Script saved to: ${target}`);
}

function run(args) {
  const child = spawn(process.execPath, args, {
    // ponytail: keep the caller's cwd so relative paths in scripts and in
    // PW_ARTIFACT_DIR resolve against the user's project, not the skill install.
    cwd: process.cwd(),
    env: {
      ...process.env,
      NODE_PATH: fs.existsSync(nodeModules) ? nodeModules : tmpNodeModules,
      PLAYWRIGHT_BROWSERS_PATH: process.env.PLAYWRIGHT_BROWSERS_PATH || '/tmp/pw-browsers',
      PW_SKILL_DIR: skillDir,
    },
    stdio: 'inherit',
  });
  const handlers = new Map();
  child.on('exit', (code, signal) => {
    if (!signal) process.exit(code ?? 1);
    // Re-raise so callers and shells see an interrupt rather than a plain failure.
    for (const [name, handler] of handlers) process.off(name, handler);
    process.kill(process.pid, signal);
  });
  child.on('error', error => {
    console.error(`Failed to start Node.js: ${error.message}`);
    process.exit(1);
  });
  for (const signal of ['SIGINT', 'SIGTERM']) {
    const handler = () => {
      child.kill(signal);
      // ponytail: child traps or ignores the signal? escalate so the parent cannot hang
      setTimeout(() => child.kill('SIGKILL'), 2000).unref();
    };
    handlers.set(signal, handler);
    process.on(signal, handler);
  }
}

ensurePlaywright();

const args = process.argv.slice(2);
if (args[0] === '-e' || args[0] === '--eval') {
  const source = args.slice(1).join(' ');
  if (!source) {
    console.error('Usage: node run.js -e "await page.goto(\'https://example.com\')"');
    process.exit(1);
  }
  const helpersPath = JSON.stringify(path.join(skillDir, 'lib/helpers'));
  const fastCdpFile = path.join(skillDir, 'lib/fast-cdp.js');
  const scoutFile = path.join(skillDir, 'lib/scout.js');
  const fastCdpLine = fs.existsSync(fastCdpFile)
    ? `const fastCdp = require(${JSON.stringify(fastCdpFile)});\n`
    : '';
  const scoutLine = fs.existsSync(scoutFile)
    ? `const scout = require(${JSON.stringify(scoutFile)});\n`
    : '';
  const prefix = `const { chromium, firefox, webkit, devices } = require('playwright');\nconst helpers = require(${helpersPath});\n${fastCdpLine}${scoutLine}`;
  // ponytail: exit once the snippet settles so a snippet that leaves the browser open
  // cannot hang; the empty writes flush queued output first (pipe writes are async).
  const exit = "async () => { for (const s of [process.stdout, process.stderr]) await new Promise(r => s.write('', r)); process.exit(process.exitCode ?? 0); }";
  run(['-e', `${prefix}\n(async () => {\n  try {\n    ${source}\n  } catch (error) {\n    console.error(error.stack || error.message);\n    process.exitCode = 1;\n  }\n})().finally(${exit});`]);
} else if (args[0]) {
  const file = path.resolve(args[0]);
  if (!fs.existsSync(file)) {
    console.error(`Script not found: ${file}`);
    process.exit(1);
  }
  saveScript(file);
  run([file, ...args.slice(1)]);
} else if (!process.stdin.isTTY) {
  console.error('Stdin execution is no longer supported. Use a script file or `-e`.');
  process.exit(1);
} else {
  console.error('Usage: node run.js <script.js> [args...]');
  console.error('   or: node run.js -e "await page.goto(\'https://example.com\')"');
  process.exit(1);
}
