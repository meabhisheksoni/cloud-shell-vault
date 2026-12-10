#!/usr/bin/env node
/**
 * lazy-mcp-gateway.js
 * On-Demand Lazy MCP Proxy Gateway for Antigravity & Gemini CLI (Linux + Windows).
 *
 * Intercepts MCP initialization and tool discovery requests in a 100% cold state
 * with ZERO background backend RAM usage. Wakes the real backend child process only
 * when a live tool invocation occurs, and reaps the full process group/tree on idle or exit.
 */

const fs = require('fs');
const path = require('path');
const { spawn, execSync } = require('child_process');

const serverName = process.argv[2];

if (!serverName) {
  process.stderr.write('[lazy-mcp-gateway] Error: Server name argument required (e.g. codebase-memory-mcp)\n');
  process.exit(1);
}

const CATALOG_DIR = path.join(__dirname, 'catalog');
const SERVERS_FILE = path.join(__dirname, 'servers.json');
const IDLE_TIMEOUT_MS = parseInt(process.env.LAZY_MCP_IDLE_TIMEOUT_MS || '300000', 10);
const HANDSHAKE_TIMEOUT_MS = 30000;

let serversCache = null;
function loadServers() {
  if (serversCache) return serversCache;
  if (!fs.existsSync(SERVERS_FILE)) {
    process.stderr.write(`[lazy-mcp-gateway] Missing servers.json at ${SERVERS_FILE}\n`);
    process.exit(1);
  }
  serversCache = JSON.parse(fs.readFileSync(SERVERS_FILE, 'utf8'));
  return serversCache;
}

function getServerEntry(name) {
  const all = loadServers();
  const entry = all[name];
  if (!entry) {
    process.stderr.write(`[lazy-mcp-gateway] Unknown server name: ${name}\n`);
    process.exit(1);
  }
  return entry;
}

function getServerConfig(name) {
  const entry = getServerEntry(name);
  return {
    command: entry.command,
    args: entry.args || [],
    cwd: entry.cwd || undefined,
    env: {
      ...process.env,
      ...(entry.env || {})
    }
  };
}

function getServerMetadata(name) {
  const entry = getServerEntry(name);
  return {
    serverInfo: entry.serverInfo || { name, version: '1.0.0' },
    capabilities: entry.capabilities || { tools: {} },
    instructions: entry.instructions || ''
  };
}

let childState = 'cold'; // 'cold' | 'spawning' | 'ready'
let childProc = null;
let savedClientInitMsg = null;
let pendingHandshakeId = null;
let pendingQueue = [];
const activeRequests = new Map();
let idleTimer = null;
let handshakeTimer = null;
let catalogCache = null;

function getCatalogTools() {
  if (catalogCache) return catalogCache;
  const catPath = path.join(CATALOG_DIR, `${serverName}.json`);
  if (fs.existsSync(catPath)) {
    try {
      const raw = JSON.parse(fs.readFileSync(catPath, 'utf8'));
      catalogCache = Array.isArray(raw) ? raw : (raw.tools || []);
      return catalogCache;
    } catch (err) {
      process.stderr.write(`[lazy-mcp-gateway][${serverName}] Error parsing catalog: ${err.message}\n`);
    }
  } else {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Catalog not found at ${catPath}\n`);
  }
  catalogCache = [];
  return catalogCache;
}

function sendToClient(obj) {
  process.stdout.write(JSON.stringify(obj) + '\n');
}

function clearIdleTimer() {
  if (idleTimer) {
    clearTimeout(idleTimer);
    idleTimer = null;
  }
}

function resetIdleTimer() {
  clearIdleTimer();
  if (childState === 'ready' && childProc && activeRequests.size === 0 && pendingQueue.length === 0) {
    idleTimer = setTimeout(onIdleTimeout, IDLE_TIMEOUT_MS);
  }
}

function clearHandshakeTimer() {
  if (handshakeTimer) {
    clearTimeout(handshakeTimer);
    handshakeTimer = null;
  }
}

function killChildProcess() {
  clearIdleTimer();
  clearHandshakeTimer();
  if (!childProc) return;
  const proc = childProc;
  const pid = proc.pid;
  childProc = null;
  childState = 'cold';

  if (!pid) return;

  if (process.platform === 'win32') {
    try {
      execSync(`taskkill /F /T /PID ${pid}`, { stdio: 'ignore' });
      process.stderr.write(`[lazy-mcp-gateway][${serverName}] Reaped child tree PID ${pid}\n`);
    } catch (_) {}
  } else {
    try {
      // Kill the entire process group (-pgid) so helper daemons (e.g. --cbm-daemon) never orphan on POSIX.
      process.kill(-pid, 'SIGKILL');
      process.stderr.write(`[lazy-mcp-gateway][${serverName}] Reaped child process group -${pid}\n`);
    } catch (_) {
      try {
        proc.kill('SIGKILL');
      } catch (_) {}
    }
  }
}

function onIdleTimeout() {
  if (activeRequests.size > 0 || pendingQueue.length > 0) {
    resetIdleTimer();
    return;
  }
  process.stderr.write(`[lazy-mcp-gateway][${serverName}] Idle timeout (${IDLE_TIMEOUT_MS}ms) elapsed. Reaping child group...\n`);
  killChildProcess();
}

function flushPendingWithError(errorMessage) {
  for (const queued of pendingQueue) {
    if (queued.id !== undefined && queued.id !== null) {
      sendToClient({
        jsonrpc: '2.0',
        id: queued.id,
        error: { code: -32000, message: errorMessage }
      });
    }
  }
  pendingQueue = [];

  for (const [id] of activeRequests.entries()) {
    sendToClient({
      jsonrpc: '2.0',
      id: id,
      error: { code: -32000, message: errorMessage }
    });
  }
  activeRequests.clear();
}

function startChildAndForward(initialMsg) {
  pendingQueue.push(initialMsg);
  childState = 'spawning';

  const cfg = getServerConfig(serverName);
  process.stderr.write(`[lazy-mcp-gateway][${serverName}] Waking backend: ${cfg.command} ${cfg.args.join(' ')}\n`);

  try {
    childProc = spawn(cfg.command, cfg.args, {
      cwd: cfg.cwd || process.cwd(),
      env: cfg.env,
      windowsHide: true,
      detached: process.platform !== 'win32',
      stdio: ['pipe', 'pipe', 'pipe']
    });
  } catch (err) {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Spawn exception: ${err.message}\n`);
    childState = 'cold';
    flushPendingWithError(`Spawn error: ${err.message}`);
    return;
  }

  childProc.stdin.on('error', (err) => {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Child stdin error: ${err.message}\n`);
  });

  childProc.on('error', (err) => {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Child process error: ${err.message}\n`);
    killChildProcess();
    flushPendingWithError(`Backend server error: ${err.message}`);
  });

  const currentChild = childProc;
  currentChild.on('exit', (code, signal) => {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Child exited (code=${code}, signal=${signal})\n`);
    if (childProc === currentChild) {
      childProc = null;
      childState = 'cold';
      clearIdleTimer();
      clearHandshakeTimer();
      flushPendingWithError(`Backend server exited with code ${code}`);
    }
  });

  childProc.stderr.on('data', (chunk) => {
    process.stderr.write(chunk);
  });

  let childStdoutBuffer = '';
  childProc.stdout.on('data', (chunk) => {
    childStdoutBuffer += chunk.toString('utf8');
    const lines = childStdoutBuffer.split('\n');
    childStdoutBuffer = lines.pop();

    for (const line of lines) {
      const trimmed = line.trim();
      if (!trimmed) continue;

      let parsed;
      try {
        parsed = JSON.parse(trimmed);
      } catch (err) {
        process.stderr.write(`[lazy-mcp-gateway][${serverName}] Non-JSON child stdout filtered: ${trimmed}\n`);
        continue;
      }

      handleChildMessage(parsed);
    }
  });

  const initId = '__lazy_gw_init_' + Date.now();
  pendingHandshakeId = initId;

  clearHandshakeTimer();
  handshakeTimer = setTimeout(() => {
    if (childState === 'spawning') {
      process.stderr.write(`[lazy-mcp-gateway][${serverName}] Handshake timeout (${HANDSHAKE_TIMEOUT_MS}ms) elapsed\n`);
      killChildProcess();
      flushPendingWithError('Backend initialization handshake timed out');
    }
  }, HANDSHAKE_TIMEOUT_MS);

  const initPayload = {
    jsonrpc: '2.0',
    id: initId,
    method: 'initialize',
    params: savedClientInitMsg?.params || {
      protocolVersion: '2024-11-05',
      capabilities: {},
      clientInfo: { name: 'lazy-gateway', version: '1.0.0' }
    }
  };

  childProc.stdin.write(JSON.stringify(initPayload) + '\n');
}

function handleChildMessage(parsed) {
  if (childState === 'spawning' && parsed.id === pendingHandshakeId) {
    pendingHandshakeId = null;
    clearHandshakeTimer();

    if (childProc && childProc.stdin.writable) {
      childProc.stdin.write(JSON.stringify({
        jsonrpc: '2.0',
        method: 'notifications/initialized'
      }) + '\n');
    }

    childState = 'ready';

    const queueToFlush = [...pendingQueue];
    pendingQueue = [];

    for (const queued of queueToFlush) {
      if (queued.id !== undefined && queued.id !== null) {
        activeRequests.set(queued.id, Date.now());
      }
      if (childProc && childProc.stdin.writable) {
        childProc.stdin.write(JSON.stringify(queued) + '\n');
      }
    }

    if (activeRequests.size === 0) {
      resetIdleTimer();
    } else {
      clearIdleTimer();
    }
    return;
  }

  if (parsed.id !== undefined && parsed.id !== null) {
    activeRequests.delete(parsed.id);
  }

  if (activeRequests.size === 0 && pendingQueue.length === 0) {
    resetIdleTimer();
  } else {
    clearIdleTimer();
  }

  sendToClient(parsed);
}

function handleClientLine(line) {
  let msg;
  try {
    msg = JSON.parse(line);
  } catch (err) {
    process.stderr.write(`[lazy-mcp-gateway][${serverName}] Client input parse error: ${line}\n`);
    return;
  }

  if (process.env.LAZY_MCP_DEBUG === '1') {
    try {
      fs.appendFileSync(path.join('/tmp', 'lazy-mcp-gateway.log'), `[${new Date().toISOString()}][${serverName}] INCOMING: method=${msg.method}, id=${msg.id}, isCold=${childState === 'cold'}\n`);
    } catch (_) {}
  }

  if (childState === 'cold') {
    if (msg.method === 'initialize') {
      savedClientInitMsg = msg;
      const meta = getServerMetadata(serverName);
      const initResult = {
        protocolVersion: msg.params?.protocolVersion || '2024-11-05',
        capabilities: meta.capabilities,
        serverInfo: meta.serverInfo
      };
      if (meta.instructions) {
        initResult.instructions = meta.instructions;
      }
      sendToClient({
        jsonrpc: '2.0',
        id: msg.id,
        result: initResult
      });
      return;
    }

    if (msg.method === 'server/discover') {
      if (msg.id !== undefined && msg.id !== null) {
        sendToClient({
          jsonrpc: '2.0',
          id: msg.id,
          error: { code: -32601, message: 'Method not found' }
        });
      }
      return;
    }

    if (msg.id === undefined || msg.id === null || (msg.method && msg.method.startsWith('notifications/'))) {
      return;
    }

    if (msg.method === 'tools/list') {
      const tools = getCatalogTools();
      sendToClient({
        jsonrpc: '2.0',
        id: msg.id,
        result: {
          tools: tools
        }
      });
      return;
    }

    if (msg.method === 'ping') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: {} });
      return;
    }

    if (msg.method === 'resources/list') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: { resources: [] } });
      return;
    }

    if (msg.method === 'resources/templates/list') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: { resourceTemplates: [] } });
      return;
    }

    if (msg.method === 'prompts/list') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: { prompts: [] } });
      return;
    }

    if (msg.method === 'roots/list') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: { roots: [] } });
      return;
    }

    if (msg.method === 'logging/setLevel') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: {} });
      return;
    }

    startChildAndForward(msg);
    return;
  }

  if (childState === 'spawning') {
    if (msg.method === 'server/discover') {
      if (msg.id !== undefined && msg.id !== null) {
        sendToClient({ jsonrpc: '2.0', id: msg.id, error: { code: -32601, message: 'Method not found' } });
      }
      return;
    }
    if (msg.method === 'tools/list') {
      sendToClient({
        jsonrpc: '2.0',
        id: msg.id,
        result: { tools: getCatalogTools() }
      });
      return;
    }
    if (msg.method === 'ping') {
      sendToClient({ jsonrpc: '2.0', id: msg.id, result: {} });
      return;
    }
    if (msg.id === undefined || msg.id === null) {
      return;
    }
    pendingQueue.push(msg);
    return;
  }

  if (childState === 'ready') {
    if (msg.method && msg.id !== undefined && msg.id !== null) {
      clearIdleTimer();
      activeRequests.set(msg.id, Date.now());
    } else {
      if (activeRequests.size === 0 && pendingQueue.length === 0) {
        resetIdleTimer();
      }
    }
    if (childProc && childProc.stdin.writable) {
      childProc.stdin.write(JSON.stringify(msg) + '\n');
    }
  }
}

let clientInputBuffer = '';
process.stdin.on('data', (chunk) => {
  clientInputBuffer += chunk.toString('utf8');
  const lines = clientInputBuffer.split('\n');
  clientInputBuffer = lines.pop();

  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    handleClientLine(trimmed);
  }
});

process.stdin.on('close', () => {
  killChildProcess();
  process.exit(0);
});

process.on('SIGINT', () => {
  killChildProcess();
  process.exit(0);
});

process.on('SIGTERM', () => {
  killChildProcess();
  process.exit(0);
});

process.on('exit', () => {
  killChildProcess();
});
