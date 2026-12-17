/**
 * NotchPanel MCP server (Streamable HTTP, stateless JSON responses).
 *
 * Endpoint: https://notchpanel.com/mcp
 *
 * Tools:
 *   notchpanel_info        product facts, pricing, install commands
 *   mac_volume_status      read mixer state of a connected Mac
 *   set_mac_volume         set system or per-app volume
 *   set_mac_mute           mute or unmute the system or one app
 *
 * The Mac tools use a Companion session: in NotchPanel open the Companion tab
 * and copy the link (https://notchpanel.com/c/<session>). The session id is
 * the only credential, same as the phone Companion page, and it expires.
 */

const PROTOCOL_VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"];
const SERVER_INFO = { name: "notchpanel", title: "NotchPanel", version: "1.0.0" };

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, GET, DELETE, OPTIONS",
  "access-control-allow-headers":
    "content-type, accept, mcp-protocol-version, mcp-session-id, authorization",
  "access-control-expose-headers": "mcp-session-id",
  "access-control-max-age": "86400",
};

const INFO_TEXT = `NotchPanel turns the MacBook notch into a control shelf.

Features
- Per-app volume: turn one app down or mute it without touching the rest.
- Worldwide Share: drop a file, get a password-protected link (10 MB free, 2 GB with a license).
- LAN Share: send files over the local network.
- Clipboard history and a file tray.
- Companion: control Mac volume from a phone, or through this MCP server.

Pricing
- Free to install, 30-day mixer trial, 10 MB worldwide Share.
- License: $9 one-time (Polar). Keeps the mixer, 2 GB Share, up to 3 Macs.

Install
- Homebrew: brew install --cask notchpanel/notchpanel/notchpanel
- npm: npm install -g @notchpanel/notchpanel
- DMG: https://notchpanel.com/NotchPanel.dmg
- The app is not notarized yet. DMG users right-click the app and choose Open once. Homebrew skips that.

Links
- Site: https://notchpanel.com
- Help: https://notchpanel.com/help
- Source: https://github.com/NotchPanel/NotchPanel
- Support: support@notchpanel.com

Controlling a Mac with this server
Open the Companion tab in NotchPanel, copy the link (https://notchpanel.com/c/<session>), and pass it as "session" to mac_volume_status, set_mac_volume or set_mac_mute.`;

const SESSION_PROP = {
  type: "string",
  description:
    "Companion session: the link from NotchPanel's Companion tab (https://notchpanel.com/c/<id>) or just the id.",
};

const TOOLS = [
  {
    name: "notchpanel_info",
    title: "About NotchPanel",
    description:
      "Describe NotchPanel (Mac notch app with per-app volume and file sharing): features, pricing, install commands and links.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
  {
    name: "mac_volume_status",
    title: "Mac volume status",
    description:
      "Read the system volume and every app volume on a Mac that has NotchPanel Companion open. Values are 0-100.",
    inputSchema: {
      type: "object",
      properties: { session: SESSION_PROP },
      required: ["session"],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
  {
    name: "set_mac_volume",
    title: "Set Mac volume",
    description:
      "Set the system volume or one app's volume on a Mac running NotchPanel. Leave app empty for the system volume. Apps are matched by name or id (see mac_volume_status).",
    inputSchema: {
      type: "object",
      properties: {
        session: SESSION_PROP,
        level: { type: "number", minimum: 0, maximum: 100, description: "Volume from 0 to 100." },
        app: { type: "string", description: "App name or id. Omit for the system volume." },
      },
      required: ["session", "level"],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false },
  },
  {
    name: "set_mac_mute",
    title: "Mute or unmute on a Mac",
    description:
      "Mute or unmute the system or one app on a Mac running NotchPanel. Leave app empty for the system.",
    inputSchema: {
      type: "object",
      properties: {
        session: SESSION_PROP,
        muted: { type: "boolean", description: "true to mute, false to unmute." },
        app: { type: "string", description: "App name or id. Omit for the system." },
      },
      required: ["session", "muted"],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false },
  },
];

function rpcResult(id, result) {
  return { jsonrpc: "2.0", id, result };
}

function rpcError(id, code, message) {
  return { jsonrpc: "2.0", id: id ?? null, error: { code, message } };
}

function textResult(text, isError = false) {
  return { content: [{ type: "text", text }], isError };
}

function parseSession(value) {
  const raw = String(value || "").trim();
  const m = raw.match(/\/c\/([a-zA-Z0-9]+)/) || raw.match(/^([a-zA-Z0-9]{8,64})$/);
  return m ? m[1] : "";
}

const pct = (v) => Math.round((Number(v) || 0) * 100);

async function loadSession(env, helpers, sessionArg) {
  const id = parseSession(sessionArg);
  if (!id) return { error: "Pass the Companion link from NotchPanel (https://notchpanel.com/c/<id>) as session." };
  const meta = await helpers.readCompanionMeta(env, id);
  if (!meta) return { error: "Session not found or expired. Open the Companion tab in NotchPanel and copy a fresh link." };
  const online = Date.now() - (meta.lastSeenAt || 0) < 2500;
  const obj = await env.SHARES.get(helpers.companionKey(id, "status.json"));
  const status = obj ? await obj.json() : { system: 1, systemMuted: false, apps: [] };
  return { id, meta, online, status };
}

function describeStatus(status, online) {
  const lines = [
    `Mac is ${online ? "connected" : "not connected right now"}.`,
    `System: ${pct(status.system)}%${status.systemMuted ? " (muted)" : ""}`,
  ];
  for (const app of status.apps || []) {
    lines.push(`${app.name} [${app.id}]: ${pct(app.volume)}%${app.muted ? " (muted)" : ""}`);
  }
  if (!(status.apps || []).length) lines.push("No apps are playing audio.");
  return lines.join("\n");
}

function findApp(status, query) {
  const q = String(query || "").trim().toLowerCase();
  if (!q) return null;
  const apps = status.apps || [];
  return (
    apps.find((a) => String(a.id).toLowerCase() === q) ||
    apps.find((a) => String(a.name || "").toLowerCase() === q) ||
    apps.find((a) => String(a.name || "").toLowerCase().includes(q)) ||
    null
  );
}

async function enqueue(env, helpers, id, command) {
  const key = helpers.companionKey(id, "commands.json");
  const obj = await env.SHARES.get(key);
  const list = obj ? await obj.json() : [];
  const current = Array.isArray(list) ? list : [];
  const target = helpers.commandTargetKey(command);
  const next = current.filter((item) => helpers.commandTargetKey(item) !== target);
  next.push(command);
  while (next.length > helpers.maxCommands) next.shift();
  await env.SHARES.put(key, JSON.stringify(next), {
    httpMetadata: { contentType: "application/json" },
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function callTool(env, helpers, name, args) {
  args = args && typeof args === "object" ? args : {};

  if (name === "notchpanel_info") return textResult(INFO_TEXT);

  if (name === "mac_volume_status") {
    const s = await loadSession(env, helpers, args.session);
    if (s.error) return textResult(s.error, true);
    return textResult(describeStatus(s.status, s.online));
  }

  if (name === "set_mac_volume") {
    const level = Number(args.level);
    if (!Number.isFinite(level) || level < 0 || level > 100) {
      return textResult("level must be a number from 0 to 100.", true);
    }
    const s = await loadSession(env, helpers, args.session);
    if (s.error) return textResult(s.error, true);
    if (!s.online) return textResult("The Mac is not connected. Make sure NotchPanel is running and Companion is open.", true);

    const value = Math.round(level) / 100;
    const appQuery = String(args.app || "").trim();
    let command;
    let label = "System";
    if (!appQuery || appQuery.toLowerCase() === "system") {
      command = { type: "volume", id: null, system: value, at: Date.now() };
    } else {
      const app = findApp(s.status, appQuery);
      if (!app) {
        return textResult(`No app matching "${appQuery}". Current apps:\n${describeStatus(s.status, s.online)}`, true);
      }
      command = { type: "volume", id: app.id, volume: value, at: Date.now() };
      label = app.name;
    }
    await enqueue(env, helpers, s.id, command);
    await sleep(700);
    const after = await loadSession(env, helpers, s.id);
    return textResult(`Sent: ${label} volume to ${Math.round(level)}%.\n${after.error ? "" : describeStatus(after.status, after.online)}`);
  }

  if (name === "set_mac_mute") {
    if (typeof args.muted !== "boolean") return textResult("muted must be true or false.", true);
    const s = await loadSession(env, helpers, args.session);
    if (s.error) return textResult(s.error, true);
    if (!s.online) return textResult("The Mac is not connected. Make sure NotchPanel is running and Companion is open.", true);

    const appQuery = String(args.app || "").trim();
    let current;
    let command;
    let label = "System";
    if (!appQuery || appQuery.toLowerCase() === "system") {
      current = Boolean(s.status.systemMuted);
      command = { type: "mute", id: null, system: true, at: Date.now() };
    } else {
      const app = findApp(s.status, appQuery);
      if (!app) {
        return textResult(`No app matching "${appQuery}". Current apps:\n${describeStatus(s.status, s.online)}`, true);
      }
      current = Boolean(app.muted);
      command = { type: "mute", id: app.id, at: Date.now() };
      label = app.name;
    }
    // The Mac treats mute as a toggle, so only send it when the state differs.
    if (current === args.muted) {
      return textResult(`${label} is already ${args.muted ? "muted" : "unmuted"}.`);
    }
    await enqueue(env, helpers, s.id, command);
    await sleep(700);
    const after = await loadSession(env, helpers, s.id);
    return textResult(`Sent: ${args.muted ? "mute" : "unmute"} ${label}.\n${after.error ? "" : describeStatus(after.status, after.online)}`);
  }

  return textResult(`Unknown tool: ${name}`, true);
}

async function handleMessage(msg, env, helpers) {
  if (!msg || typeof msg !== "object" || msg.jsonrpc !== "2.0" || typeof msg.method !== "string") {
    return rpcError(msg && msg.id, -32600, "Invalid Request");
  }
  const isNotification = msg.id === undefined || msg.id === null;
  switch (msg.method) {
    case "initialize": {
      const asked = msg.params && msg.params.protocolVersion;
      const protocolVersion = PROTOCOL_VERSIONS.includes(asked) ? asked : PROTOCOL_VERSIONS[0];
      return rpcResult(msg.id, {
        protocolVersion,
        capabilities: { tools: { listChanged: false } },
        serverInfo: SERVER_INFO,
        instructions:
          "NotchPanel is a Mac notch app. Call notchpanel_info for product details. To control a Mac, the user copies the link from NotchPanel's Companion tab and you pass it as session.",
      });
    }
    case "ping":
      return rpcResult(msg.id, {});
    case "tools/list":
      return rpcResult(msg.id, { tools: TOOLS });
    case "tools/call": {
      const name = msg.params && msg.params.name;
      if (!TOOLS.some((t) => t.name === name)) return rpcError(msg.id, -32602, `Unknown tool: ${name}`);
      try {
        return rpcResult(msg.id, await callTool(env, helpers, name, msg.params.arguments));
      } catch (err) {
        return rpcResult(msg.id, textResult(`Tool failed: ${String(err && err.message || err)}`, true));
      }
    }
    default:
      if (isNotification) return null;
      return rpcError(msg.id, -32601, `Method not found: ${msg.method}`);
  }
}

export async function handleMcp(request, env, helpers) {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (request.method === "GET") {
    // No server-initiated stream; clients fall back to plain POST.
    return new Response("Method not allowed", { status: 405, headers: { ...CORS, allow: "POST, OPTIONS" } });
  }
  if (request.method === "DELETE") return new Response(null, { status: 200, headers: CORS });
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405, headers: CORS });

  let body;
  try {
    body = await request.json();
  } catch {
    return new Response(JSON.stringify(rpcError(null, -32700, "Parse error")), {
      status: 400,
      headers: { ...CORS, "content-type": "application/json" },
    });
  }

  const messages = Array.isArray(body) ? body : [body];
  const replies = [];
  for (const msg of messages) {
    const reply = await handleMessage(msg, env, helpers);
    if (reply) replies.push(reply);
  }
  if (!replies.length) return new Response(null, { status: 202, headers: CORS });
  const payload = Array.isArray(body) ? replies : replies[0];
  return new Response(JSON.stringify(payload), {
    status: 200,
    headers: { ...CORS, "content-type": "application/json", "cache-control": "no-store" },
  });
}
