/**
 * catalog-generator.js
 * Generates cached MCP tool catalog JSON files from existing tool definition schemas.
 * Used by Lazy MCP Gateway to answer tools/list instantly without spawning child processes.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');

const USER_HOME = (process.env.USERPROFILE || os.homedir()).replace(/\\/g, '/');
const MCP_DEFINITIONS_BASE = path.join(USER_HOME, '.gemini/antigravity/mcp');
const MCP_CLI_DEFINITIONS_BASE = path.join(USER_HOME, '.gemini/antigravity-cli/mcp');
const CATALOG_DEST_BASE = path.join(__dirname, 'catalog');

const SERVERS = [
  'codebase-memory-mcp'
];

function generateCatalogForServer(serverName) {
  let sourceDir = path.join(MCP_DEFINITIONS_BASE, serverName);
  if (!fs.existsSync(sourceDir)) {
    sourceDir = path.join(MCP_CLI_DEFINITIONS_BASE, serverName);
  }
  const destFile = path.join(CATALOG_DEST_BASE, `${serverName}.json`);

  if (!fs.existsSync(sourceDir)) {
    console.error(`[catalog-generator] Source directory does not exist (keeping bundled catalog if present): ${sourceDir}`);
    return;
  }

  const files = fs.readdirSync(sourceDir).filter(f => f.endsWith('.json'));
  const tools = [];

  for (const file of files) {
    const filePath = path.join(sourceDir, file);
    try {
      const raw = fs.readFileSync(filePath, 'utf8');
      const toolDef = JSON.parse(raw);

      if (!toolDef.name) {
        continue;
      }

      const toolEntry = {
        name: toolDef.name,
        description: toolDef.description || ''
      };

      if (toolDef.title) toolEntry.title = toolDef.title;
      toolEntry.inputSchema = toolDef.inputSchema || toolDef.parameters || { type: 'object', properties: {} };
      if (toolDef.outputSchema) toolEntry.outputSchema = toolDef.outputSchema;
      if (toolDef.annotations) toolEntry.annotations = toolDef.annotations;

      tools.push(toolEntry);
    } catch (err) {
      console.error(`[catalog-generator] Error reading ${filePath}:`, err.message);
    }
  }

  tools.sort((a, b) => a.name.localeCompare(b.name));
  fs.mkdirSync(CATALOG_DEST_BASE, { recursive: true });
  fs.writeFileSync(destFile, JSON.stringify({ tools }, null, 2), 'utf8');
  console.log(`[catalog-generator] Successfully wrote ${tools.length} tools to ${destFile}`);
}

for (const server of SERVERS) {
  generateCatalogForServer(server);
}
