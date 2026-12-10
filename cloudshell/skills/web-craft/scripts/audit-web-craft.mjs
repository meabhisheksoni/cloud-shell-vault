import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, "..");

let errors = 0;

function fail(msg) {
  console.error(`[FAIL] ${msg}`);
  errors++;
}

function ok(msg) {
  console.log(`[OK] ${msg}`);
}

const skillPath = path.join(root, "SKILL.md");
const skillText = fs.readFileSync(skillPath, "utf8");
const skillBytes = Buffer.byteLength(skillText, "utf8");
const skillLines = skillText.split(/\r?\n/).length;

if (skillBytes >= 24000) fail(`SKILL.md exceeds 24,000-byte preload cap (${skillBytes} bytes)`);
else ok(`SKILL.md byte size safe: ${skillBytes} bytes (${skillLines} lines)`);

if (skillLines > 500) fail(`SKILL.md exceeds 500-line bound (${skillLines} lines)`);

const requiredTargets = [
  "references/architecture-conflict-rules.md",
  "library/taste-skill/SKILL.md",
  "library/taste-skill/references/effects-usage.md",
  "library/taste-skill/scripts/gate.mjs",
  "library/anatomy/SKILL.md",
  "library/anatomy/kit/iso-kit.mjs",
  "library/gsap-skills/gsap-scrolltrigger/SKILL.md",
  "library/emil-web/animate/SKILL.md",
  "library/emil-web/choreograph/SKILL.md",
  "library/emil-web/mobile-native/SKILL.md",
  "library/threejs-web/cloudai-threejs/threejs-fundamentals.md",
  "library/threejs-web/cloudai-threejs/threejs-shaders.md",
  "library/threejs-web/webgpu-threejs-tsl/SKILL.md",
  "library/threejs-web/mengto-scroll-shaders/build-threejs-scroll-worlds.md",
  "library/freshtech-web/animejs.md",
  "library/qa-critics/jury/SKILL.md",
  "library/qa-critics/vercel-web/web-design-guidelines.md",
];

for (const rel of requiredTargets) {
  const full = path.join(root, rel);
  if (!fs.existsSync(full)) fail(`Missing required target: ${rel}`);
}
ok(`Verified ${requiredTargets.length} target modules exist`);

if (fs.existsSync(path.join(root, "library/emil-web/animate-expo"))) {
  fail("Mobile skill animate-expo leaked into web-craft library");
} else {
  ok("Mobile-only animate-expo cleanly excluded from web-craft");
}

for (const authored of ["SKILL.md", "references/architecture-conflict-rules.md"]) {
  const text = fs.readFileSync(path.join(root, authored), "utf8").toLowerCase();
  if (text.includes("impeccable") || text.includes("ui-ux-pro-max")) {
    fail(`Forbidden excluded skill string found in ${authored}`);
  }
}
ok("Zero excluded skill references in authored web-craft files");

if (errors > 0) process.exit(1);
console.log("\nweb-craft static audit PASSED.");
