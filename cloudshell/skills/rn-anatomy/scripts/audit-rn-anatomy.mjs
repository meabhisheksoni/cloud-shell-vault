#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const SKILL_ROOT = path.resolve(__dirname, '..');

const args = process.argv.slice(2);
let targetDir = null;
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--target' && args[i + 1]) {
    targetDir = path.resolve(args[i + 1]);
    i++;
  }
}

const failures = [];

function checkExists(relPath) {
  const full = path.join(SKILL_ROOT, relPath);
  if (!fs.existsSync(full)) {
    failures.push(`Missing required skill file: ${relPath}`);
    return null;
  }
  return full;
}

// 1. Self-audit SKILL.md budget and relative links
const skillPath = checkExists('SKILL.md');
if (skillPath) {
  const content = fs.readFileSync(skillPath, 'utf8');
  const bytes = Buffer.byteLength(content, 'utf8');
  const lines = content.split(/\r?\n/).length;
  if (bytes > 20000) {
    failures.push(`SKILL.md exceeds safe byte budget (${bytes} > 20000 bytes)`);
  }
  if (lines > 450) {
    failures.push(`SKILL.md exceeds concise line budget (${lines} > 450 lines)`);
  }
  const linkRegex = /\[[^\]]+\]\(([^)#:\s]+)\)/g;
  for (const match of content.matchAll(linkRegex)) {
    const rel = match[1];
    if (!fs.existsSync(path.join(SKILL_ROOT, rel))) {
      failures.push(`Broken relative link in SKILL.md: ${rel}`);
    }
  }
  console.log(`[OK] SKILL.md size: ${bytes} bytes (${lines} lines)`);
}

// 2. Verify required kit and reference files
const expectedKit = [
  'kit/iso.ts',
  'kit/tones.ts',
  'kit/draw.tsx',
  'kit/live.ts',
  'kit/figure.tsx',
  'kit/skia-iso.ts',
];
const expectedRefs = [
  'references/craft-and-metaphors.md',
  'references/worklets-gestures-haptics.md',
  'references/skia-picture-and-shaders.md',
  'references/geometry-lathe-tubes-audit.md',
  'references/verification-and-goldens.md',
];

for (const rel of [...expectedKit, ...expectedRefs]) {
  checkExists(rel);
}
if (failures.length === 0) {
  console.log(`[OK] Verified ${expectedKit.length} kit files and ${expectedRefs.length} reference files`);
}

// 3. Verify excluded global skills never leak anywhere in rn-anatomy
function walkFiles(dir, exts) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (['node_modules', '.git', 'android', 'ios', 'dist', 'build', '.expo'].includes(entry.name)) {
      continue;
    }
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...walkFiles(full, exts));
    } else if (!exts || exts.some((e) => entry.name.endsWith(e))) {
      out.push(full);
    }
  }
  return out;
}

const forbiddenGlobalTokens = ['impeccable', 'ui-ux-pro-max'];
for (const file of walkFiles(SKILL_ROOT, ['.md', '.ts', '.tsx', '.js', '.mjs'])) {
  if (path.resolve(file) === path.resolve(__filename)) continue;
  const text = fs.readFileSync(file, 'utf8').toLowerCase();
  for (const tok of forbiddenGlobalTokens) {
    if (text.includes(tok)) {
      failures.push(`Forbidden excluded skill reference "${tok}" in ${path.relative(SKILL_ROOT, file)}`);
    }
  }
}

// 4. Shared runtime trap scanner for TypeScript/JS React Native source files
function stripComments(src) {
  return src
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/^\s*\/\/.*$/gm, '');
}

function scanSourceTree(rootDir, label) {
  const sourceFiles = walkFiles(rootDir, ['.ts', '.tsx', '.js', '.jsx']);
  for (const file of sourceFiles) {
    const raw = fs.readFileSync(file, 'utf8');
    const text = stripComments(raw);
    const rel = path.relative(rootDir, file);

    if (/from\s+['"]uniwind['"]/.test(text)) {
      failures.push(`[${label}] Unsupported import "uniwind" in ${rel}`);
    }
    if (/from\s+['"]panelui-native['"]/.test(text)) {
      failures.push(`[${label}] Unsupported import "panelui-native" in ${rel}`);
    }
    if (/import\s*\{[^}]*\brunOnJS\b[^}]*\}\s*from\s*['"]react-native-reanimated['"]/.test(text)) {
      failures.push(`[${label}] Deprecated runOnJS import from react-native-reanimated in ${rel}; use scheduleOnRN from react-native-worklets`);
    }
    if (/Skia\.Path\.Make\s*\(/.test(text)) {
      failures.push(`[${label}] Deprecated Skia.Path.Make() in ${rel}; use Skia.PathBuilder.Make()`);
    }
    if (/import\s*\{[^}]*\buseClock\b[^}]*\}\s*from\s*['"]@shopify\/react-native-skia['"]/.test(text)) {
      failures.push(`[${label}] Deprecated useClock import from @shopify/react-native-skia in ${rel}`);
    }
    if (/<Canvas\b[^>]*\bonLayout\s*=/.test(text)) {
      failures.push(`[${label}] Deprecated <Canvas onLayout=...> in ${rel}; use onSize={sv}`);
    }
    if (/\btimeSinceFirstFrame\b/.test(text)) {
      failures.push(`[${label}] Unsafe timeSinceFirstFrame usage in ${rel}; use frame.timestamp with start sentinel`);
    }
    if (/<feGaussianBlur\b/.test(text)) {
      failures.push(`[${label}] Unsupported Android SVG filter <feGaussianBlur> in ${rel}`);
    }
    if (
      /from\s+['"]@shopify\/react-native-skia['"]/.test(text) &&
      /import\s*\{[^}]*\binterpolateColor\b[^}]*\}\s*from\s*['"]react-native-reanimated['"]/.test(text)
    ) {
      failures.push(`[${label}] Reanimated interpolateColor paired with Skia in ${rel}; use interpolateColors from @shopify/react-native-skia`);
    }
    if (/<Animated\.View(?![^>]*collapsable\s*=\s*\{false\})/.test(text) && /<(Svg|IsoStage)\b/.test(text)) {
      failures.push(`[${label}] <Animated.View> wrapping SVG/IsoStage missing collapsable={false} in ${rel}`);
    }
  }
  return sourceFiles.length;
}

const kitCount = scanSourceTree(path.join(SKILL_ROOT, 'kit'), 'rn-anatomy/kit');
if (failures.length === 0) {
  console.log(`[OK] Kit source hygiene scan clean (${kitCount} files, zero runtime traps)`);
}

if (targetDir) {
  if (!fs.existsSync(targetDir)) {
    failures.push(`Target directory does not exist: ${targetDir}`);
  } else {
    const targetCount = scanSourceTree(targetDir, 'target');
    console.log(`[INFO] Audited target directory: ${targetDir} (${targetCount} source files scanned)`);
  }
}

if (failures.length > 0) {
  console.error('\nrn-anatomy audit FAILED:');
  for (const f of failures) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}

console.log('\nrn-anatomy audit PASSED.');
