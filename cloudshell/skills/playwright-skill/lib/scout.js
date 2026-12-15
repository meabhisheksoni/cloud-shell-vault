#!/usr/bin/env node
/**
 * Read-only site discovery, bounded /tmp telemetry, catch-only drift detection,
 * and zero-secret / zero-bloat playbook validation.
 */
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { probeVisibleUI, withTiming } = require('./fast-cdp');

const PERF_DIR = '/tmp/agent-browser-perf';
const MAX_SITE_FILE_BYTES = 32 * 1024;
const MAX_SITE_RUNS = 20;
const MAX_PERF_DIR_BYTES = 2 * 1024 * 1024;
const MAX_PLAYBOOK_LINES = 250;

const ANTI_BOT_PATTERNS = [
  { name: 'captcha_challenge', re: /(type the characters you see|verify you are human|complete the security check|recaptcha|hcaptcha)/i },
  { name: 'cloudflare_turnstile', re: /(just a moment\.\.\.|checking your browser|cf-turnstile|challenges\.cloudflare\.com)/i },
  { name: 'auth_gate', re: /(auth\.openai\.com|two-factor authentication|enter verification code|unusual login activity)/i },
  { name: 'rate_limit', re: /(too many requests|rate limit exceeded|try again later|temporarily locked|http 429)/i },
];

const SECRET_PATTERNS = [
  { name: 'bearer_token', re: /\bBearer\s+[A-Za-z0-9._~+/=-]{16,}/i },
  { name: 'x_session_cookie', re: /\b(?:auth_token|ct0|sessionid|__Secure-[A-Za-z0-9_]+)\s*[:=]\s*["']?[A-Za-z0-9._~+/=-]{12,}/i },
  { name: 'raw_cookie_header', re: /(?:^|[\s{,])"?cookie"?\s*:\s*["'][^"'\n]{16,}/im },
  { name: 'github_pat', re: /\bgh[pousr]_[A-Za-z0-9_]{20,}\b/ },
  { name: 'google_api_key', re: /\bAIza[0-9A-Za-z_-]{20,}\b/ },
  { name: 'openai_like_key', re: /\bsk-[A-Za-z0-9]{16,}\b/ },
  { name: 'slack_token', re: /\bxox[baprs]-[A-Za-z0-9-]{10,}\b/ },
];

function sanitizeSiteName(site) {
  const cleaned = String(site || 'unknown')
    .toLowerCase()
    .replace(/^https?:\/\//, '')
    .replace(/[^a-z0-9._-]+/g, '-')
    .replace(/\.+/g, '.')
    .replace(/^-+|-+$/g, '')
    .slice(0, 64);
  return cleaned && cleaned !== '.' && cleaned !== '..' ? cleaned : 'unknown';
}

function redactSecrets(text) {
  let out = String(text || '');
  for (const { re } of SECRET_PATTERNS) {
    out = out.replace(new RegExp(re.source, `${re.flags.replace('g', '')}g`), '[REDACTED]');
  }
  return out;
}

function detectAntiBotState(text, url = '') {
  const combined = `${String(url)}\n${String(text || '').slice(0, 2000)}`;
  for (const { name, re } of ANTI_BOT_PATTERNS) {
    if (re.test(combined)) return { blocked: true, reason: name };
  }
  return { blocked: false, reason: null };
}

/** Strictly read-only site discovery: scans visible interactive DOM + anti-bot gates with 0 clicks. */
async function scoutPage(page, { limit = 40 } = {}) {
  const [ui, meta] = await Promise.all([
    probeVisibleUI(page, limit),
    page.evaluate(() => ({
      url: location.href,
      title: document.title,
      bodySnippet: (document.body?.innerText || '').trim().slice(0, 1200),
    })),
  ]);
  const antiBot = detectAntiBotState(meta.bodySnippet, meta.url);
  const safeControls = [];
  const destructiveControls = [];
  const multiMatchControls = [];

  for (const c of ui.controls) {
    if (c.isDestructive) destructiveControls.push(c.label);
    else safeControls.push(c);
    if (c.selector && c.matchCount > 1) {
      multiMatchControls.push({ label: c.label, selector: c.selector, matchCount: c.matchCount });
    }
  }
  return {
    url: ui.url,
    title: ui.title,
    antiBot,
    safeCount: safeControls.length,
    destructiveCount: destructiveControls.length,
    multiMatchControls,
    controls: ui.controls,
  };
}

/** Evict oldest telemetry logs if /tmp/agent-browser-perf exceeds 2 MB cap. */
function enforcePerfQuota() {
  try {
    const entries = fs.readdirSync(PERF_DIR)
      .filter((f) => f.endsWith('.jsonl'))
      .map((f) => {
        const p = path.join(PERF_DIR, f);
        try {
          const st = fs.statSync(p);
          return { p, size: st.size, mtime: st.mtimeMs };
        } catch {
          return null;
        }
      })
      .filter(Boolean)
      .sort((a, b) => a.mtime - b.mtime);

    let total = entries.reduce((sum, e) => sum + e.size, 0);
    while (total > MAX_PERF_DIR_BYTES && entries.length > 0) {
      const oldest = entries.shift();
      try {
        fs.unlinkSync(oldest.p);
        total -= oldest.size;
      } catch {
        // Ignore ENOENT when concurrent workers clean or rotate logs simultaneously.
      }
    }
  } catch {
    // Telemetry maintenance must never break browser workflows.
  }
}

/** Flush step metrics once via atomic POSIX append; compacts >32 KB logs safely using temp+rename. */
function writePerfRun(site, record) {
  try {
    fs.mkdirSync(PERF_DIR, { recursive: true });
    const file = path.join(PERF_DIR, `${sanitizeSiteName(site)}.jsonl`);
    const safeRec = {
      ts: new Date().toISOString(),
      mode: record?.mode || 'cdp',
      totalMs: Number(record?.totalMs) || 0,
      ok: Boolean(record?.ok),
      steps: Array.isArray(record?.steps)
        ? record.steps.slice(0, 40).map((s) => ({
            step: String(s.step || ''),
            ok: Boolean(s.ok),
            ms: Number(s.ms) || 0,
            ...(s.err ? { err: redactSecrets(s.err).slice(0, 120) } : {}),
          }))
        : [],
    };
    fs.appendFileSync(file, `${JSON.stringify(safeRec)}\n`, 'utf8');

    if (fs.statSync(file).size > MAX_SITE_FILE_BYTES) {
      const lines = fs.readFileSync(file, 'utf8').trim().split('\n').slice(-MAX_SITE_RUNS);
      const tmp = `${file}.tmp-${process.pid}-${crypto.randomBytes(3).toString('hex')}`;
      try {
        fs.writeFileSync(tmp, `${lines.join('\n')}\n`, 'utf8');
        fs.renameSync(tmp, file);
      } finally {
        if (fs.existsSync(tmp)) fs.unlinkSync(tmp);
      }
    }
    enforcePerfQuota();
    return file;
  } catch {
    return null;
  }
}

function readPerfSummary(site) {
  const file = path.join(PERF_DIR, `${sanitizeSiteName(site)}.jsonl`);
  if (!fs.existsSync(file)) return { site: sanitizeSiteName(site), runs: 0, recent: [] };
  const recent = [];
  for (const line of fs.readFileSync(file, 'utf8').trim().split('\n').filter(Boolean).slice(-MAX_SITE_RUNS)) {
    try {
      recent.push(JSON.parse(line));
    } catch {
      // Skip malformed partial lines without failing reads.
    }
  }
  return { site: sanitizeSiteName(site), runs: recent.length, recent };
}

/**
 * Catch-only drift/anti-bot helper: adds ZERO CDP overhead on the happy path.
 * Invoked only inside catch {} to distinguish bot blocks from semantic UI drift.
 */
async function catchDrift(page, site = 'site', step = 'action', err) {
  if (err?.code === 'ANTI_BOT_GATE') return err;
  try {
    const liveScout = await scoutPage(page, { limit: 35 });
    if (liveScout.antiBot.blocked) {
      err.code = 'ANTI_BOT_GATE';
      err.gate = liveScout.antiBot;
    } else {
      err.code = 'UI_DRIFT_DETECTED';
      err.driftReport = {
        site: sanitizeSiteName(site),
        driftedStep: step,
        originalError: redactSecrets(err?.message || err),
        liveScout,
      };
    }
  } catch {
    // Keep original error intact if page crashed or navigated away.
  }
  return err;
}

async function runFastStep(page, { site = 'site', step = 'action', actionFn, metrics = null }) {
  try {
    return await withTiming(metrics, step, actionFn);
  } catch (err) {
    throw await catchDrift(page, site, step, err);
  }
}

/** Validate playbook hygiene: blocks secrets, PII emails, placeholders, and >250-line bloat. */
function verifyPlaybook(filePath) {
  const errors = [];
  const warnings = [];
  if (!fs.existsSync(filePath)) return { ok: false, file: filePath, lines: 0, errors: ['File does not exist'], warnings };
  const text = fs.readFileSync(filePath, 'utf8');
  const lines = text.split('\n');
  if (!text.trim()) errors.push('Playbook file is empty');
  if (lines.length > MAX_PLAYBOOK_LINES) errors.push(`Line count ${lines.length} exceeds cap (${MAX_PLAYBOOK_LINES})`);
  if (!/^#\s+\S/m.test(lines.slice(0, 5).join('\n'))) errors.push('Missing Markdown H1 title near top of playbook');
  if (/\b(TBD|FIXME|TODO_SELECTOR|PLACEHOLDER)\b/.test(text)) {
    errors.push('Contains unresolved placeholder token (TBD/FIXME/TODO_SELECTOR)');
  }

  lines.forEach((line, idx) => {
    const ln = idx + 1;
    for (const { name, re } of SECRET_PATTERNS) {
      if (re.test(line)) errors.push(`Line ${ln}: potential secret (${name})`);
    }
    const emailMatches = line.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g) || [];
    for (const em of emailMatches) {
      if (!/@(example\.com|users\.noreply\.github\.com|test\.local)$/i.test(em)) {
        errors.push(`Line ${ln}: potential email PII (${em})`);
      }
    }
    if (/(page\.mouse\.click|fastClick)\(\s*(?:cdp\s*,\s*)?\d+\s*,\s*\d+\s*\)/.test(line)) {
      warnings.push(`Line ${ln}: bare hardcoded pixel click detected; prefer semantic locator or dynamic boundingBox()`);
    }
  });
  return { ok: errors.length === 0, file: filePath, lines: lines.length, errors, warnings };
}

if (require.main === module) {
  const args = process.argv.slice(2);
  if (args[0] === '--verify-playbook' && args.length > 1) {
    const results = args.slice(1).map(verifyPlaybook);
    console.log(JSON.stringify(results, null, 2));
    process.exit(results.every((r) => r.ok) ? 0 : 1);
  } else if (args[0] === '--perf-summary' && args[1]) {
    console.log(JSON.stringify(readPerfSummary(args[1]), null, 2));
    process.exit(0);
  } else {
    console.error('Usage: node scout.js --verify-playbook <file...> | --perf-summary <site>');
    process.exit(2);
  }
}

module.exports = {
  PERF_DIR,
  sanitizeSiteName,
  redactSecrets,
  detectAntiBotState,
  scoutPage,
  writePerfRun,
  readPerfSummary,
  catchDrift,
  runFastStep,
  verifyPlaybook,
};
