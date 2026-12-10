#!/usr/bin/env node
/**
 * Audit React Native / Reanimated v4 / Three.js / Skia animation files for
 * common UI-thread stalls, Android crashes, spring traps, and deprecated APIs.
 *
 * Usage: node audit-motion-hygiene.mjs <file-or-directory> [...]
 */
import fs from 'node:fs';
import path from 'node:path';

const TARGET_EXTS = new Set(['.ts', '.tsx', '.js', '.jsx']);

const CHECKS = [
  {
    id: 'legacy-srgb-encoding',
    severity: 'ERROR',
    regex: /\bsRGBEncoding\b/,
    message: 'Replace THREE.sRGBEncoding with THREE.SRGBColorSpace (r150+).',
  },
  {
    id: 'legacy-rbe-loader',
    severity: 'ERROR',
    regex: /\bRGBELoader\b/,
    message: 'Replace RGBELoader with HDRLoader from three/addons/loaders/HDRLoader.js.',
  },
  {
    id: 'legacy-three-clock',
    severity: 'WARN',
    regex: /\bnew\s+(?:THREE\.)?Clock\s*\(/,
    message: 'Prefer THREE.Timer (r186+) or R3F useFrame clamped delta over THREE.Clock.',
  },
  {
    id: 'expo-three-deprecated',
    severity: 'WARN',
    regex: /from\s+['"]expo-three['"]/,
    message: 'Avoid unmaintained expo-three; load local assets via expo-asset + TextureLoader + SRGBColorSpace.',
  },
  {
    id: 'pan-responder-js-thread',
    severity: 'WARN',
    regex: /\bPanResponder\.create\b/,
    message: 'Avoid PanResponder on UI interactions; use react-native-gesture-handler UI-thread gestures.',
  },
  {
    id: 'legacy-runonjs',
    severity: 'WARN',
    regex: /\brunOnJS\s*\(|\brunOnUI\s*\(/,
    message: 'Reanimated 4 replaces runOnJS/runOnUI with scheduleOnRN/scheduleOnUI from react-native-worklets.',
  },
  {
    id: 'raw-cubic-bezier-string',
    severity: 'ERROR',
    regex: /transitionTimingFunction\s*:\s*['"]cubic-bezier\(|animationTimingFunction\s*:\s*['"]cubic-bezier\(/,
    message: 'Reanimated 4 rejects raw cubic-bezier strings; import cubicBezier(...) from react-native-reanimated.',
  },
  {
    id: 'non-native-r3f-import',
    severity: 'WARN',
    regex: /from\s+['"]@react-three\/fiber['"](?!\/native)/,
    message: 'Verify target: React Native apps MUST import from @react-three/fiber/native or @react-three/native.',
  },
  {
    id: 'perspective-not-first',
    severity: 'WARN',
    regex: /transform\s*:\s*\[\s*(?!\{\s*perspective\b)[^;\]]{1,260}\{\s*perspective\s*:/,
    message: '{ perspective: ... } MUST appear first in transform arrays before rotateX/rotateY/rotateZ.',
  },
  {
    id: 'reanimated4-missing-mass',
    severity: 'WARN',
    regex: /withSpring\s*\([^)]*\{\s*(?=[^}]*\bdamping\s*:)(?=[^}]*\bstiffness\s*:)(?![^}]*\bmass\s*:)/,
    message: 'In Reanimated 4 custom { damping, stiffness } merges over mass: 4; pass explicit mass: 1 or { duration, dampingRatio }.',
  },
  {
    id: 'alloc-inside-useframe',
    severity: 'WARN',
    regex: /useFrame\s*\([\s\S]{0,400}?new\s+(?:THREE\.)?(?:Vector2|Vector3|Quaternion|Matrix4|Euler|Color)\s*\(/,
    message: 'Possible per-frame math object allocation inside useFrame; hoist scratch instances outside useFrame.',
  },
  {
    id: 'unclamped-frame-delta',
    severity: 'WARN',
    regex: /useFrameCallback\s*\([^)]*timeSincePreviousFrame(?![\s\S]{0,200}Math\.min)/,
    message: 'Verify timeSincePreviousFrame null check and upper clamping (<= 0.05s) to prevent background resume spikes.',
  },
];

function walk(entryPath, outFiles) {
  if (!fs.existsSync(entryPath)) return;
  const stat = fs.statSync(entryPath);
  if (stat.isFile()) {
    if (TARGET_EXTS.has(path.extname(entryPath))) {
      outFiles.push(entryPath);
    }
    return;
  }
  if (!stat.isDirectory()) return;
  for (const name of fs.readdirSync(entryPath)) {
    if (name === 'node_modules' || name === '.git' || name === 'dist' || name === 'android' || name === 'ios') {
      continue;
    }
    walk(path.join(entryPath, name), outFiles);
  }
}

const args = process.argv.slice(2);
const targets = args.length > 0 ? args : ['.'];
const files = [];
for (const t of targets) walk(path.resolve(t), files);

const findings = [];
for (const file of files) {
  const src = fs.readFileSync(file, 'utf8');
  for (const check of CHECKS) {
    const match = check.regex.exec(src);
    if (match) {
      const line = src.slice(0, match.index).split(/\r?\n/).length;
      findings.push({ file, line, severity: check.severity, id: check.id, message: check.message });
    }
  }
}

if (findings.length === 0) {
  console.log(`PASS: Audited ${files.length} file(s) with 0 motion hygiene findings.`);
  process.exit(0);
}

for (const f of findings) {
  console.log(`[${f.severity}] ${f.file}:${f.line} (${f.id}) ${f.message}`);
}
const errors = findings.filter((f) => f.severity === 'ERROR').length;
console.log(`SUMMARY: ${findings.length} finding(s) across ${files.length} file(s) (${errors} error(s)).`);
process.exit(errors > 0 ? 1 : 0);
