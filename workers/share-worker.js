/**
 * NotchPanel site + password-gated worldwide file shares (R2).
 *
 * POST /api/share/upload  — multipart: file, password, days?
 * GET  /t/:id             — unlock page
 * POST /api/share/unlock  — { id, password } → short-lived download token
 * GET  /api/share/download/:id?token= — streams file from R2
 * Everything else → static site assets (also mirrored to WEB R2 on deploy).
 */

const encoder = new TextEncoder();

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const path = url.pathname;

    try {
      if (path === "/api/share/upload" && request.method === "POST") {
        return await upload(request, env);
      }
      if (path === "/api/share/unlock" && request.method === "POST") {
        return await unlock(request, env);
      }
      if (path.startsWith("/api/share/download/") && request.method === "GET") {
        return await download(request, env, path);
      }
      if (path.startsWith("/t/")) {
        const id = path.slice(3).split("/")[0];
        if (!id) return new Response("Not found", { status: 404 });
        if (request.method === "GET") return unlockPage(id, env);
        return new Response("Method not allowed", { status: 405 });
      }
    } catch (err) {
      return json({ error: String(err?.message || err) }, 500);
    }

    // Static marketing site
    if (env.ASSETS) {
      return env.ASSETS.fetch(request);
    }
    return new Response("NotchPanel", { status: 200 });
  },
};

async function upload(request, env) {
  const secret = request.headers.get("x-notchpanel-upload") || "";
  if (!env.UPLOAD_SECRET || secret !== env.UPLOAD_SECRET) {
    return json({ error: "Unauthorized" }, 401);
  }

  const maxBytes = Number(env.MAX_BYTES || 104857600);
  const form = await request.formData();
  const file = form.get("file");
  const password = String(form.get("password") || "");
  const days = Math.min(30, Math.max(1, Number(form.get("days") || 7)));

  if (!(file instanceof File)) return json({ error: "file required" }, 400);
  if (password.length < 4) return json({ error: "password must be at least 4 characters" }, 400);
  if (file.size <= 0 || file.size > maxBytes) {
    return json({ error: `file must be between 1 byte and ${maxBytes} bytes` }, 400);
  }

  const id = crypto.randomUUID().replace(/-/g, "").slice(0, 16);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const hash = await hashPassword(password, salt);
  const expiresAt = Date.now() + days * 24 * 60 * 60 * 1000;
  const fileName = file.name || "file";

  const meta = {
    id,
    fileName,
    size: file.size,
    createdAt: Date.now(),
    expiresAt,
    maxDownloads: 20,
    downloads: 0,
    salt: b64(salt),
    hash: b64(hash),
  };

  await env.SHARES.put(`transfers/${id}/meta.json`, JSON.stringify(meta), {
    httpMetadata: { contentType: "application/json" },
  });
  await env.SHARES.put(`transfers/${id}/file`, file.stream(), {
    httpMetadata: {
      contentType: file.type || "application/octet-stream",
      contentDisposition: `attachment; filename="${fileName.replace(/"/g, "")}"`,
    },
    customMetadata: { fileName },
  });

  const base = (env.PUBLIC_BASE || new URL(request.url).origin).replace(/\/$/, "");
  return json({
    id,
    url: `${base}/t/${id}`,
    expiresAt,
    fileName,
    size: file.size,
  });
}

async function unlock(request, env) {
  const body = await request.json().catch(() => ({}));
  const id = String(body.id || "").replace(/[^a-zA-Z0-9]/g, "");
  const password = String(body.password || "");
  if (!id || !password) return json({ error: "id and password required" }, 400);

  const meta = await readMeta(env, id);
  if (!meta) return json({ error: "Link not found or expired" }, 404);
  if (Date.now() > meta.expiresAt) {
    await wipe(env, id);
    return json({ error: "Link expired" }, 410);
  }
  if (meta.downloads >= (meta.maxDownloads || 20)) {
    return json({ error: "Download limit reached" }, 410);
  }

  const ok = await verifyPassword(password, meta.salt, meta.hash);
  if (!ok) return json({ error: "Wrong password" }, 403);

  const token = await mintToken(env, id);
  meta.downloads = (meta.downloads || 0) + 1;
  await env.SHARES.put(`transfers/${id}/meta.json`, JSON.stringify(meta), {
    httpMetadata: { contentType: "application/json" },
  });

  return json({
    token,
    fileName: meta.fileName,
    downloadURL: `/api/share/download/${id}?token=${encodeURIComponent(token)}`,
  });
}

async function download(request, env, path) {
  const id = path.split("/").pop();
  const url = new URL(request.url);
  const token = url.searchParams.get("token") || "";
  if (!(await checkToken(env, id, token))) {
    return json({ error: "Invalid or expired token" }, 403);
  }

  const meta = await readMeta(env, id);
  if (!meta || Date.now() > meta.expiresAt) return json({ error: "Expired" }, 410);

  const obj = await env.SHARES.get(`transfers/${id}/file`);
  if (!obj) return json({ error: "Missing file" }, 404);

  const headers = new Headers();
  obj.writeHttpMetadata(headers);
  headers.set("etag", obj.httpEtag);
  headers.set(
    "content-disposition",
    `attachment; filename="${(meta.fileName || "file").replace(/"/g, "")}"`
  );
  return new Response(obj.body, { headers });
}

function unlockPage(id, env) {
  const base = (env.PUBLIC_BASE || "").replace(/\/$/, "") || "";
  const html = `<!doctype html>
<html lang="en">
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>NotchPanel Share</title>
<style>
  :root { color-scheme: light; }
  body { margin: 0; min-height: 100vh; display: grid; place-items: center; font: 15px/1.45 Inter, system-ui, sans-serif; background: #f6f4f1; color: #111; }
  .card { width: min(420px, 92vw); background: #fff; border: 1px solid #e6e1d8; border-radius: 16px; padding: 28px; }
  h1 { font: 600 22px/1.2 Outfit, system-ui, sans-serif; margin: 0 0 8px; letter-spacing: -0.03em; }
  p { margin: 0 0 18px; color: #666; }
  label { display: block; font-size: 12px; color: #666; margin-bottom: 6px; }
  input { width: 100%; box-sizing: border-box; border: 1px solid #ddd; border-radius: 10px; padding: 12px 14px; font: inherit; }
  button { margin-top: 14px; width: 100%; border: 0; border-radius: 10px; padding: 12px 14px; background: #0016d7; color: #fff; font: 600 14px inherit; cursor: pointer; }
  .err { color: #b00020; margin-top: 12px; font-size: 13px; min-height: 1.2em; }
  .ok { color: #0a7a3e; margin-top: 12px; font-size: 13px; }
</style>
<body>
  <div class="card">
    <h1>NotchPanel</h1>
    <p>Enter the password to download this file.</p>
    <label for="pw">Password</label>
    <input id="pw" type="password" autocomplete="current-password" />
    <button id="go" type="button">Unlock download</button>
    <div class="err" id="err"></div>
    <div class="ok" id="ok"></div>
  </div>
  <script>
    const id = ${JSON.stringify(id)};
    const err = document.getElementById('err');
    const ok = document.getElementById('ok');
    document.getElementById('go').onclick = async () => {
      err.textContent = ''; ok.textContent = '';
      const password = document.getElementById('pw').value;
      const res = await fetch('/api/share/unlock', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ id, password })
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) { err.textContent = data.error || 'Could not unlock'; return; }
      ok.textContent = 'Starting download…';
      location.href = data.downloadURL;
    };
  </script>
</body>
</html>`;
  return new Response(html, {
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
  });
}

async function readMeta(env, id) {
  const obj = await env.SHARES.get(`transfers/${id}/meta.json`);
  if (!obj) return null;
  return obj.json();
}

async function wipe(env, id) {
  await env.SHARES.delete(`transfers/${id}/meta.json`);
  await env.SHARES.delete(`transfers/${id}/file`);
}

async function hashPassword(password, salt) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt, iterations: 100000, hash: "SHA-256" },
    key,
    256
  );
  return new Uint8Array(bits);
}

async function verifyPassword(password, saltB64, hashB64) {
  const salt = fromB64(saltB64);
  const expected = fromB64(hashB64);
  const actual = await hashPassword(password, salt);
  if (actual.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < actual.length; i++) diff |= actual[i] ^ expected[i];
  return diff === 0;
}

async function mintToken(env, id) {
  const raw = crypto.getRandomValues(new Uint8Array(24));
  const token = b64(raw).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  await env.SHARES.put(
    `transfers/${id}/tokens/${token}`,
    JSON.stringify({ exp: Date.now() + 5 * 60 * 1000 }),
    { httpMetadata: { contentType: "application/json" } }
  );
  return token;
}

async function checkToken(env, id, token) {
  if (!token) return false;
  const obj = await env.SHARES.get(`transfers/${id}/tokens/${token}`);
  if (!obj) return false;
  const data = await obj.json();
  return Date.now() <= (data.exp || 0);
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}

function b64(bytes) {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s);
}

function fromB64(text) {
  const bin = atob(text);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
