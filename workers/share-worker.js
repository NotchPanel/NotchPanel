/**
 * NotchPanel site + password-gated worldwide file shares (R2)
 * + public companion relay (Mac polls outbound; phone uses HTTPS).
 *
 * POST   /api/share/upload  — multipart: file, password, days?, emails?
 * DELETE /api/share/:id     — wipe meta + file from R2 (upload secret)
 * GET    /t/:id             — unlock page
 * POST   /api/share/unlock  — { id, password } → short-lived download token
 * GET    /api/share/download/:id?token= — streams file from R2
 *
 * POST   /api/companion/session — Mac creates public companion session
 * PUT    /api/companion/session/:id/status — Mac pushes mixer status
 * GET    /api/companion/session/:id/commands — Mac drains phone commands
 * GET    /api/companion/session/:id/status — Phone reads mixer status
 * POST   /api/companion/session/:id/command — Phone enqueues volume/mute
 * DELETE /api/companion/session/:id — Mac ends session
 * GET    /c/:id — public companion page
 *
 * Everything else → static site assets.
 *
 * Optional recipient emails are sent via Zoho Mail (India DC) from
 * noreply@notchpanel.com (ZOHO_FROM). Requires Worker secrets:
 * ZOHO_CLIENT_ID, ZOHO_CLIENT_SECRET, ZOHO_REFRESH_TOKEN
 * and optional ZOHO_ACCOUNT_ID (auto-resolved when missing).
 */

const encoder = new TextEncoder();
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MAX_EMAILS = 10;
const COMPANION_TTL_MS = 4 * 60 * 60 * 1000;
const COMPANION_MAX_COMMANDS = 40;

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
      const revokeMatch = path.match(/^\/api\/share\/([a-zA-Z0-9]+)$/);
      if (revokeMatch && request.method === "DELETE") {
        return await revokeShare(request, env, revokeMatch[1]);
      }

      if (path === "/api/companion/session" && request.method === "POST") {
        return await companionCreate(request, env);
      }
      const companionMatch = path.match(/^\/api\/companion\/session\/([a-zA-Z0-9]+)(?:\/(status|commands|command|sync))?$/);
      if (companionMatch) {
        const id = companionMatch[1];
        const action = companionMatch[2] || "";
        if (!action && request.method === "DELETE") {
          return await companionDelete(request, env, id);
        }
        if (action === "sync" && request.method === "POST") {
          return await companionSync(request, env, id);
        }
        if (action === "status" && request.method === "PUT") {
          return await companionPutStatus(request, env, id);
        }
        if (action === "status" && request.method === "GET") {
          return await companionGetStatus(env, id);
        }
        if (action === "commands" && request.method === "GET") {
          return await companionDrainCommands(request, env, id);
        }
        if (action === "command" && request.method === "POST") {
          return await companionEnqueueCommand(request, env, id);
        }
        return new Response("Method not allowed", { status: 405 });
      }

      if (path.startsWith("/c/")) {
        const id = path.slice(3).split("/")[0];
        if (!id) return new Response("Not found", { status: 404 });
        if (request.method === "GET") return companionPage(id);
        return new Response("Method not allowed", { status: 405 });
      }

      if (path.startsWith("/t/")) {
        const id = path.slice(3).split("/")[0];
        if (!id) return new Response("Not found", { status: 404 });
        if (request.method === "GET") return await unlockPage(id, env);
        return new Response("Method not allowed", { status: 405 });
      }
    } catch (err) {
      return json({ error: String(err?.message || err) }, 500);
    }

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
  const emails = parseEmails(form.get("emails"));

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
  const shareURL = `${base}/t/${id}`;

  let emailed = [];
  let emailErrors = [];
  if (emails.length > 0) {
    const result = await sendZohoShareEmails(env, {
      emails,
      id,
      fileName,
      size: file.size,
      shareURL,
      password,
      expiresAt,
    });
    emailed = result.emailed;
    emailErrors = result.emailErrors;
  }

  return json({
    id,
    url: shareURL,
    expiresAt,
    fileName,
    size: file.size,
    emailed,
    emailErrors,
  });
}

function parseEmails(raw) {
  const text = String(raw || "");
  if (!text.trim()) return [];
  const seen = new Set();
  const out = [];
  for (const part of text.split(/[,;\s]+/)) {
    const email = part.trim().toLowerCase();
    if (!email || seen.has(email)) continue;
    if (!EMAIL_RE.test(email)) continue;
    seen.add(email);
    out.push(email);
    if (out.length >= MAX_EMAILS) break;
  }
  return out;
}

async function sendZohoShareEmails(env, { emails, id, fileName, size, shareURL, password, expiresAt }) {
  const emailed = [];
  const emailErrors = [];

  if (!env.ZOHO_CLIENT_ID || !env.ZOHO_CLIENT_SECRET || !env.ZOHO_REFRESH_TOKEN) {
    return {
      emailed,
      emailErrors: ["Email is not configured (Zoho refresh token missing)."],
    };
  }

  let accessToken;
  let accountId;
  try {
    accessToken = await zohoAccessToken(env);
    accountId = env.ZOHO_ACCOUNT_ID || (await zohoAccountId(accessToken));
    if (!accountId) throw new Error("Could not resolve Zoho account id");
  } catch (err) {
    return {
      emailed,
      emailErrors: [`Zoho auth failed: ${String(err?.message || err)}`],
    };
  }

  const base = (env.PUBLIC_BASE || "https://notchpanel.com").replace(/\/$/, "");
  const from = env.ZOHO_FROM || env.MAIL_FROM || "noreply@notchpanel.com";
  const expiryLabel = formatExpiryDate(expiresAt);
  const sizeLabel = formatBytes(size || 0);
  const reportURL = `${base}/report?content.content_id=${encodeURIComponent(id || "")}&content.customerSpecific.contentType=transfer`;
  const helpURL = `${base}/help`;
  const aboutURL = `${base}/explore`;
  const legalURL = `${base}/legal/terms`;
  const securityURL = `${base}/legal/principles-of-content-protection`;
  const notifyURL = `${base}/notifications`;
  const contactsHelpURL = `${base}/help-emails`;
  const safeName = escapeHtml(fileName);
  const safeURL = escapeHtml(shareURL);
  const safePassword = escapeHtml(password);
  const safeExpiry = escapeHtml(expiryLabel);
  const safeSize = escapeHtml(sizeLabel);
  const safeReport = escapeHtml(reportURL);
  const safeHelp = escapeHtml(helpURL);
  const safeAbout = escapeHtml(aboutURL);
  const safeLegal = escapeHtml(legalURL);
  const safeSecurity = escapeHtml(securityURL);
  const safeNotify = escapeHtml(notifyURL);
  const safeContactsHelp = escapeHtml(contactsHelpURL);
  const subject = `Someone sent you a file via NotchPanel`;
  const textBody = [
    `Someone sent you a file via NotchPanel.`,
    ``,
    `1 item, ${sizeLabel} in total · Expires on ${expiryLabel}`,
    ``,
    `Get your files: ${shareURL}`,
    ``,
    `Download link`,
    shareURL,
    ``,
    `1 item`,
    fileName,
    sizeLabel,
    ``,
    `Password: ${password}`,
    ``,
    `Sharing your content on NotchPanel?`,
    `You're always in control.`,
    `Discover how we keep your content secure: ${securityURL}`,
    ``,
    `Help: ${helpURL}`,
    `About us / Explore: ${aboutURL}`,
    `Legal: ${legalURL}`,
    ``,
    `To make sure our emails arrive, please add noreply@notchpanel.com to your contacts.`,
    `Tips: ${contactsHelpURL}`,
    ``,
    `Want to receive fewer emails like this? Update your notification settings here: ${notifyURL}`,
    ``,
    `Report this Transfer: ${reportURL}`,
    ``,
    `NotchPanel · https://notchpanel.com`,
  ].join("\n");

  const html = `
<!doctype html>
<html>
<body style="margin:0;padding:0;background:#f1f1f1;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#f1f1f1;padding:28px 12px;">
    <tr><td align="center">
      <table role="presentation" width="560" cellspacing="0" cellpadding="0" style="max-width:560px;width:100%;background:#ffffff;border-radius:8px;overflow:hidden;font-family:Helvetica,Arial,sans-serif;color:#161616;">
        <tr>
          <td style="padding:32px 32px 0;">
            <p style="margin:0 0 8px;font-size:22px;line-height:1.3;font-weight:700;">Someone sent you a file</p>
            <p style="margin:0 0 28px;font-size:14px;line-height:1.45;color:#707070;">1 item, ${safeSize} in total · Expires on ${safeExpiry}</p>
          </td>
        </tr>
        <tr>
          <td style="padding:0 32px 8px;" align="center">
            <img src="https://notchpanel.com/media/icon.png?v=3" width="40" height="40" alt="NotchPanel" style="display:block;border:0;border-radius:10px;margin:0 auto 18px;"/>
            <a href="${safeURL}" style="display:inline-block;background:#409fff;color:#ffffff;text-decoration:none;font-size:16px;font-weight:700;padding:14px 28px;border-radius:999px;mso-padding-alt:0;">&#8202;&#8202;&#8202;&#8202;Get your files&#8202;&#8202;&#8202;&#8202;</a>
          </td>
        </tr>
        <tr>
          <td style="padding:28px 32px 8px;">
            <p style="margin:0 0 8px;font-size:12px;font-weight:700;letter-spacing:0.02em;color:#707070;">Download link</p>
            <p style="margin:0 0 22px;font-size:13px;line-height:1.4;word-break:break-all;"><a href="${safeURL}" style="color:#409fff;text-decoration:underline;">${safeURL}</a></p>
            <p style="margin:0 0 10px;font-size:12px;font-weight:700;color:#707070;">1 item</p>
            <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border:1px solid #e8e8e8;border-radius:8px;">
              <tr>
                <td style="padding:14px 16px;">
                  <p style="margin:0 0 4px;font-size:15px;font-weight:600;color:#161616;">${safeName}</p>
                  <p style="margin:0;font-size:13px;color:#707070;">${safeSize}</p>
                </td>
              </tr>
            </table>
            <p style="margin:16px 0 0;font-size:13px;color:#707070;">Password: <strong style="color:#161616;">${safePassword}</strong></p>
          </td>
        </tr>
        <tr>
          <td style="padding:28px 32px 8px;">
            <p style="margin:0 0 6px;font-size:15px;font-weight:700;color:#161616;">Sharing your content on NotchPanel?</p>
            <p style="margin:0 0 8px;font-size:14px;color:#464646;">You're always in control.</p>
            <p style="margin:0 0 22px;font-size:13px;"><a href="${safeSecurity}" style="color:#409fff;text-decoration:underline;">Discover how we keep your content secure</a></p>
            <p style="margin:0;font-size:13px;line-height:1.6;">
              <a href="${safeHelp}" style="color:#707070;text-decoration:underline;">Help</a>&nbsp;&nbsp;
              <a href="${safeAbout}" style="color:#707070;text-decoration:underline;">About us</a>&nbsp;&nbsp;
              <a href="${safeLegal}" style="color:#707070;text-decoration:underline;">Legal</a>
            </p>
          </td>
        </tr>
        <tr>
          <td style="padding:18px 32px 32px;">
            <p style="margin:0 0 10px;font-size:12px;line-height:1.55;color:#707070;">To make sure our emails arrive, please add <a href="mailto:noreply@notchpanel.com" style="color:#707070;text-decoration:underline;">noreply@notchpanel.com</a> to <a href="${safeContactsHelp}" style="color:#707070;text-decoration:underline;">your contacts</a>.</p>
            <p style="margin:0 0 10px;font-size:12px;line-height:1.55;color:#707070;">Want to receive fewer emails like this? <a href="${safeNotify}" style="color:#707070;text-decoration:underline;">Update your notification settings here</a>.</p>
            <p style="margin:0 0 18px;font-size:12px;line-height:1.55;"><a href="${safeReport}" style="color:#707070;text-decoration:underline;">Report this Transfer</a></p>
            <p style="margin:0;font-size:11px;line-height:1.5;color:#9a9a9a;">NotchPanel · <a href="https://notchpanel.com" style="color:#9a9a9a;text-decoration:none;">notchpanel.com</a></p>
          </td>
        </tr>
      </table>
    </td></tr>
  </table>
</body>
</html>`;

  for (const to of emails) {
    try {
      await zohoSendMail(accessToken, accountId, { from, to, subject, text: textBody, html });
      emailed.push(to);
    } catch (err) {
      emailErrors.push(`${to}: ${String(err?.message || err)}`);
    }
  }

  return { emailed, emailErrors };
}

async function zohoAccessToken(env) {
  const body = new URLSearchParams({
    refresh_token: env.ZOHO_REFRESH_TOKEN,
    client_id: env.ZOHO_CLIENT_ID,
    client_secret: env.ZOHO_CLIENT_SECRET,
    grant_type: "refresh_token",
  });
  const res = await fetch("https://accounts.zoho.in/oauth/v2/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new Error(data.error || data.message || `token HTTP ${res.status}`);
  }
  return data.access_token;
}

async function zohoAccountId(accessToken) {
  const res = await fetch("https://mail.zoho.in/api/accounts", {
    headers: { Authorization: `Zoho-oauthtoken ${accessToken}` },
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data?.data?.errorCode || data?.message || `accounts HTTP ${res.status}`);
  }
  const list = data?.data || data?.accounts || [];
  const match =
    list.find((a) => {
      const emails = [
        a.primaryEmailAddress,
        a.mailboxAddress,
        a.incomingUserName,
        ...(Array.isArray(a.emailAddress) ? a.emailAddress.map((e) => e.mailId || e) : [a.emailAddress]),
      ]
        .filter(Boolean)
        .map((e) => String(e).toLowerCase());
      return (
          emails.includes("noreply@notchpanel.com") ||
          emails.includes("support@notchpanel.com") ||
          emails.includes("share@notchpanel.com") ||
          emails.includes("sales@notchpanel.com") ||
          emails.some((e) => e.endsWith("@notchpanel.com"))
        );
    }) || list[0];
  return match ? String(match.accountId || match.account_id || "") : "";
}

async function zohoSendMail(accessToken, accountId, { from, to, subject, text, html }) {
  const res = await fetch(`https://mail.zoho.in/api/accounts/${accountId}/messages`, {
    method: "POST",
    headers: {
      Authorization: `Zoho-oauthtoken ${accessToken}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      fromAddress: from,
      toAddress: to,
      subject,
      content: html,
      mailFormat: "html",
      askReceipt: "no",
    }),
  });
  const data = await res.json().catch(() => ({}));
  const detail =
    data?.data?.moreInfo ||
    data?.data?.errorCode ||
    data?.status?.description ||
    data?.message ||
    data?.error ||
    `send HTTP ${res.status}`;
  if (!res.ok) {
    throw new Error(detail);
  }
  // Zoho sometimes returns 200 with status error in body
  if (data?.status?.code && Number(data.status.code) >= 400) {
    throw new Error(detail);
  }
  return data;
}

function escapeHtml(value) {
  return String(value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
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

async function unlockPage(id, env) {
  const clean = String(id || "").replace(/[^a-zA-Z0-9]/g, "");
  const meta = await readMeta(env, clean);
  const expired = !meta || Date.now() > (meta.expiresAt || 0);
  const fileName = meta?.fileName || "Shared file";
  const safeName = escapeHtml(fileName);
  const sizeLabel = formatBytes(meta?.size || 0);
  const safeSize = escapeHtml(sizeLabel);
  const expiresIn = expired ? "" : formatExpiresIn(meta?.expiresAt || 0);
  const safeExpiresIn = escapeHtml(expiresIn);
  const ext = String(fileName).includes(".") ? String(fileName).split(".").pop().toUpperCase() : "FILE";
  const safeExt = escapeHtml(ext.slice(0, 8));
  const reportHref = `/report?content.content_id=${encodeURIComponent(clean)}&content.customerSpecific.contentType=transfer`;
  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<meta name="theme-color" content="#f1f1f1"/>
<title>NotchPanel · Download</title>
<link rel="icon" href="/media/icon.png?v=3"/>
<link rel="preconnect" href="https://fonts.googleapis.com"/>
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin/>
<link href="https://fonts.googleapis.com/css2?family=DM+Sans:wght@400;500;600;700&display=swap" rel="stylesheet"/>
<style>
  :root {
    color-scheme: light;
    --bg: #f1f1f1;
    --ink: #161616;
    --muted: #707070;
    --line: #e4e4e4;
    --panel: #ffffff;
    --accent: #409fff;
    --accent-press: #2f8ae6;
    --bad: #b42318;
    --ok: #0b7a45;
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; min-height: 100%; }
  body {
    font: 15px/1.45 "DM Sans", system-ui, sans-serif;
    color: var(--ink);
    background: var(--bg);
    -webkit-font-smoothing: antialiased;
  }
  .shell {
    min-height: 100vh;
    display: grid;
    grid-template-rows: auto auto 1fr auto;
    gap: 18px;
    padding: 20px 24px 18px;
  }
  .top {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
  }
  .brand {
    display: inline-flex;
    align-items: center;
    gap: 10px;
    color: var(--ink);
    text-decoration: none;
    font-weight: 700;
    font-size: 18px;
    letter-spacing: -0.03em;
  }
  .brand img {
    width: 36px;
    height: 36px;
    border-radius: 9px;
    display: block;
  }
  .top-actions { display: flex; gap: 10px; align-items: center; }
  .go {
    border: 0;
    border-radius: 999px;
    padding: 11px 18px;
    background: var(--accent);
    color: #fff;
    font: 700 14px "DM Sans", system-ui, sans-serif;
    cursor: pointer;
    display: inline-flex;
    align-items: center;
    gap: 8px;
    white-space: nowrap;
  }
  .go:hover { background: var(--accent-press); }
  .go:disabled { opacity: 0.65; cursor: wait; }
  .meta {
    color: var(--muted);
    font-size: 13px;
  }
  .meta strong { color: var(--ink); font-weight: 600; }
  .stage {
    width: min(980px, 100%);
    margin: 0 auto;
    align-self: start;
    padding-top: 8px;
  }
  .preview {
    width: min(340px, 100%);
    background: var(--panel);
    border: 1px solid var(--line);
    border-radius: 18px;
    overflow: hidden;
    box-shadow: 0 10px 30px rgba(0,0,0,0.04);
  }
  .preview-art {
    aspect-ratio: 4 / 5;
    display: grid;
    place-items: center;
    background:
      radial-gradient(120% 80% at 20% 0%, rgba(64,159,255,0.18), transparent 55%),
      radial-gradient(100% 70% at 100% 100%, rgba(106,92,255,0.14), transparent 50%),
      #fafafa;
    color: #3767ea;
  }
  .preview-meta { padding: 16px 16px 18px; border-top: 1px solid var(--line); }
  .preview-meta strong {
    display: block;
    font-size: 15px;
    font-weight: 600;
    letter-spacing: -0.01em;
    word-break: break-word;
  }
  .preview-meta span {
    display: block;
    margin-top: 4px;
    color: var(--muted);
    font-size: 13px;
  }
  .unlock {
    margin-top: 22px;
    width: min(340px, 100%);
    background: var(--panel);
    border: 1px solid var(--line);
    border-radius: 16px;
    padding: 16px;
  }
  .unlock label {
    display: block;
    margin: 0 0 8px;
    font-size: 13px;
    font-weight: 500;
    color: var(--muted);
  }
  .field { display: flex; gap: 8px; }
  input[type="password"], input[type="text"] {
    width: 100%;
    border: 1px solid var(--line);
    border-radius: 12px;
    padding: 12px 14px;
    font: inherit;
    background: #fff;
    color: var(--ink);
    outline: none;
  }
  input:focus {
    border-color: var(--accent);
    box-shadow: 0 0 0 3px rgba(64,159,255,0.18);
  }
  .eye {
    border: 1px solid var(--line);
    background: #fff;
    border-radius: 12px;
    width: 46px;
    height: 46px;
    color: var(--muted);
    cursor: pointer;
    flex: 0 0 auto;
  }
  .msg { min-height: 1.3em; margin-top: 12px; font-size: 13px; }
  .msg.err { color: var(--bad); }
  .msg.ok { color: var(--ok); }
  .gone {
    width: min(440px, 100%);
    background: var(--panel);
    border: 1px solid var(--line);
    border-radius: 16px;
    padding: 28px 24px;
  }
  .gone h1 {
    margin: 0 0 8px;
    font-size: 1.7rem;
    letter-spacing: -0.03em;
  }
  .gone p { margin: 0; color: var(--muted); }
  .foot {
    text-align: center;
    color: var(--muted);
    font-size: 12px;
  }
  .foot a { color: var(--muted); }
  @media (max-width: 640px) {
    .shell { padding: 16px; }
    .top { flex-wrap: wrap; }
  }
</style>
</head>
<body>
  <div class="shell">
    <div class="top">
      <a class="brand" href="https://notchpanel.com">
        <img src="/media/icon.png?v=3" width="36" height="36" alt=""/>
        NotchPanel
      </a>
      ${expired ? "" : `
      <div class="top-actions">
        <button class="go" id="goTop" type="button" form="form">
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden="true">
            <path d="M12 3v12" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
            <path d="M7 11l5 5 5-5" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M4 19h16" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
          </svg>
          Download all
        </button>
      </div>`}
    </div>
    ${expired ? "" : `<p class="meta">expires in <strong>${safeExpiresIn}</strong> · contains <strong>1 file</strong></p>`}
    <main class="stage">
      ${expired ? `
      <div class="gone">
        <h1>This transfer has ended.</h1>
        <p>Ask for a new NotchPanel share — links expire on purpose.</p>
      </div>` : `
      <div class="preview">
        <div class="preview-art" aria-hidden="true">
          <div style="text-align:center">
            <svg width="56" height="56" viewBox="0 0 24 24" fill="none">
              <path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8l-5-5Z" stroke="currentColor" stroke-width="1.5"/>
              <path d="M14 3v5h5" stroke="currentColor" stroke-width="1.5"/>
            </svg>
            <div style="margin-top:10px;font-size:13px;font-weight:700;letter-spacing:0.06em;color:#707070">${safeExt}</div>
          </div>
        </div>
        <div class="preview-meta">
          <strong>${safeName}</strong>
          <span>${safeSize} · Password protected</span>
        </div>
      </div>
      <form class="unlock" id="form" autocomplete="on">
        <label for="pw">Password</label>
        <div class="field">
          <input id="pw" name="password" type="password" autocomplete="current-password" required autofocus placeholder="Enter password"/>
          <button class="eye" id="eye" type="button" aria-label="Show password">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true">
              <path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z" stroke="currentColor" stroke-width="1.7"/>
              <circle cx="12" cy="12" r="3" stroke="currentColor" stroke-width="1.7"/>
            </svg>
          </button>
        </div>
        <button class="go" id="go" type="submit" style="margin-top:12px;width:100%;justify-content:center;border-radius:12px;">
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden="true">
            <path d="M12 3v12" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
            <path d="M7 11l5 5 5-5" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
            <path d="M4 19h16" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
          </svg>
          Download
        </button>
        <div class="msg" id="msg" role="status"></div>
      </form>`}
    </main>
    <p class="foot"><a href="${reportHref}">Report this transfer</a></p>
  </div>
  <script>
    const id = ${JSON.stringify(clean)};
    const form = document.getElementById('form');
    const goTop = document.getElementById('goTop');
    if (goTop && form) {
      goTop.addEventListener('click', () => form.requestSubmit());
    }
    if (form) {
      const pw = document.getElementById('pw');
      const eye = document.getElementById('eye');
      const go = document.getElementById('go');
      const msg = document.getElementById('msg');
      const setBusy = (busy) => {
        go.disabled = busy;
        if (goTop) goTop.disabled = busy;
      };
      eye.addEventListener('click', () => {
        const show = pw.type === 'password';
        pw.type = show ? 'text' : 'password';
        eye.setAttribute('aria-label', show ? 'Hide password' : 'Show password');
      });
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        msg.className = 'msg';
        msg.textContent = '';
        setBusy(true);
        try {
          const res = await fetch('/api/share/unlock', {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ id, password: pw.value })
          });
          const data = await res.json().catch(() => ({}));
          if (!res.ok) {
            msg.className = 'msg err';
            msg.textContent = data.error || 'Could not unlock';
            setBusy(false);
            return;
          }
          msg.className = 'msg ok';
          msg.textContent = 'Starting download…';
          location.href = data.downloadURL;
        } catch (_) {
          msg.className = 'msg err';
          msg.textContent = 'Network error. Try again.';
          setBusy(false);
        }
      });
    }
  </script>
</body>
</html>`;
  return new Response(html, {
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
  });
}

function formatBytes(n) {
  const bytes = Number(n) || 0;
  if (bytes < 1024) return `${bytes} B`;
  const units = ["KB", "MB", "GB", "TB"];
  let value = bytes / 1024;
  let i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i += 1;
  }
  const digits = value >= 100 || i === 0 ? 0 : value >= 10 ? 1 : 2;
  return `${value.toFixed(digits)} ${units[i]}`;
}

function formatExpiryDate(ts) {
  try {
    return new Date(ts).toLocaleDateString("en-GB", {
      day: "numeric",
      month: "long",
      year: "numeric",
    });
  } catch (_) {
    return new Date(ts).toUTCString();
  }
}

function formatExpiresIn(ts) {
  const ms = Math.max(0, Number(ts) - Date.now());
  const days = Math.ceil(ms / (24 * 60 * 60 * 1000));
  if (days <= 0) return "less than a day";
  if (days === 1) return "1 day";
  return `${days} days`;
}

async function readMeta(env, id) {
  const obj = await env.SHARES.get(`transfers/${id}/meta.json`);
  if (!obj) return null;
  return obj.json();
}

async function revokeShare(request, env, id) {
  const secret = request.headers.get("x-notchpanel-upload") || "";
  if (!env.UPLOAD_SECRET || secret !== env.UPLOAD_SECRET) {
    return json({ error: "Unauthorized" }, 401);
  }
  const clean = String(id || "").replace(/[^a-zA-Z0-9]/g, "");
  if (!clean) return json({ error: "id required" }, 400);

  const meta = await readMeta(env, clean);
  await wipe(env, clean);
  if (!meta) return json({ ok: true, id: clean, missing: true });
  return json({ ok: true, id: clean, fileName: meta.fileName || "" });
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

function requireUploadSecret(request, env) {
  const secret = request.headers.get("x-notchpanel-upload") || "";
  return Boolean(env.UPLOAD_SECRET && secret === env.UPLOAD_SECRET);
}

function companionKey(id, name) {
  return `companion/${id}/${name}`;
}

async function companionCreate(request, env) {
  if (!requireUploadSecret(request, env)) return json({ error: "Unauthorized" }, 401);
  const id = crypto.randomUUID().replace(/-/g, "").slice(0, 20);
  const now = Date.now();
  const meta = {
    id,
    createdAt: now,
    expiresAt: now + COMPANION_TTL_MS,
    lastSeenAt: now,
  };
  await env.SHARES.put(companionKey(id, "meta.json"), JSON.stringify(meta), {
    httpMetadata: { contentType: "application/json" },
  });
  await env.SHARES.put(
    companionKey(id, "status.json"),
    JSON.stringify({ system: 1, systemMuted: false, apps: [], updatedAt: now }),
    { httpMetadata: { contentType: "application/json" } }
  );
  await env.SHARES.put(companionKey(id, "commands.json"), JSON.stringify([]), {
    httpMetadata: { contentType: "application/json" },
  });
  const base = (env.PUBLIC_BASE || new URL(request.url).origin).replace(/\/$/, "");
  return json({
    id,
    url: `${base}/c/${id}`,
    expiresAt: meta.expiresAt,
  });
}

async function readCompanionMeta(env, id) {
  const obj = await env.SHARES.get(companionKey(id, "meta.json"));
  if (!obj) return null;
  const meta = await obj.json();
  if (!meta || Date.now() > (meta.expiresAt || 0)) {
    await wipeCompanion(env, id);
    return null;
  }
  return meta;
}

async function touchCompanion(env, meta) {
  meta.lastSeenAt = Date.now();
  meta.expiresAt = meta.lastSeenAt + COMPANION_TTL_MS;
  await env.SHARES.put(companionKey(meta.id, "meta.json"), JSON.stringify(meta), {
    httpMetadata: { contentType: "application/json" },
  });
  return meta;
}

function normalizeCompanionStatus(body) {
  return {
    system: Number(body.system ?? 1),
    systemMuted: Boolean(body.systemMuted),
    apps: Array.isArray(body.apps) ? body.apps.slice(0, 40) : [],
    updatedAt: Date.now(),
  };
}

async function drainCompanionCommands(env, id) {
  const obj = await env.SHARES.get(companionKey(id, "commands.json"));
  const commands = obj ? await obj.json() : [];
  await env.SHARES.put(companionKey(id, "commands.json"), JSON.stringify([]), {
    httpMetadata: { contentType: "application/json" },
  });
  return Array.isArray(commands) ? commands : [];
}

/** Mac: one round-trip — push status and receive pending commands. */
async function companionSync(request, env, id) {
  if (!requireUploadSecret(request, env)) return json({ error: "Unauthorized" }, 401);
  const meta = await readCompanionMeta(env, id);
  if (!meta) return json({ error: "Session not found or expired" }, 404);
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== "object") return json({ error: "status required" }, 400);
  const status = normalizeCompanionStatus(body);
  await env.SHARES.put(companionKey(id, "status.json"), JSON.stringify(status), {
    httpMetadata: { contentType: "application/json" },
  });
  const commands = await drainCompanionCommands(env, id);
  await touchCompanion(env, meta);
  return json({ ok: true, commands });
}

async function companionPutStatus(request, env, id) {
  if (!requireUploadSecret(request, env)) return json({ error: "Unauthorized" }, 401);
  const meta = await readCompanionMeta(env, id);
  if (!meta) return json({ error: "Session not found or expired" }, 404);
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== "object") return json({ error: "status required" }, 400);
  const status = normalizeCompanionStatus(body);
  await env.SHARES.put(companionKey(id, "status.json"), JSON.stringify(status), {
    httpMetadata: { contentType: "application/json" },
  });
  await touchCompanion(env, meta);
  return json({ ok: true });
}

async function companionGetStatus(env, id) {
  const meta = await readCompanionMeta(env, id);
  if (!meta) return json({ error: "Session not found or expired" }, 404);
  const obj = await env.SHARES.get(companionKey(id, "status.json"));
  if (!obj) return json({ system: 1, systemMuted: false, apps: [], online: false });
  const status = await obj.json();
  const age = Date.now() - (meta.lastSeenAt || 0);
  return json({ ...status, online: age < 2500 });
}

async function companionDrainCommands(request, env, id) {
  if (!requireUploadSecret(request, env)) return json({ error: "Unauthorized" }, 401);
  const meta = await readCompanionMeta(env, id);
  if (!meta) return json({ error: "Session not found or expired" }, 404);
  const commands = await drainCompanionCommands(env, id);
  await touchCompanion(env, meta);
  return json({ commands });
}

function commandTargetKey(command) {
  if (command.type === "volume") {
    return command.id ? `volume:${command.id}` : "volume:system";
  }
  if (command.type === "mute") {
    return command.id ? `mute:${command.id}` : "mute:system";
  }
  return `other:${command.at || 0}`;
}

async function companionEnqueueCommand(request, env, id) {
  const meta = await readCompanionMeta(env, id);
  if (!meta) return json({ error: "Session not found or expired" }, 404);
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== "object") return json({ error: "command required" }, 400);

  const type = String(body.type || "");
  if (type !== "volume" && type !== "mute") {
    return json({ error: "type must be volume or mute" }, 400);
  }
  const command = {
    type,
    id: typeof body.id === "string" ? body.id : null,
    volume: typeof body.volume === "number" ? body.volume : undefined,
    system: body.system === true || typeof body.system === "number" ? body.system : undefined,
    at: Date.now(),
  };

  const obj = await env.SHARES.get(companionKey(id, "commands.json"));
  const commands = obj ? await obj.json() : [];
  const list = Array.isArray(commands) ? commands : [];
  // Keep only the latest volume/mute per target so the queue never lags behind the finger.
  const key = commandTargetKey(command);
  const next = list.filter((item) => commandTargetKey(item) !== key);
  next.push(command);
  while (next.length > COMPANION_MAX_COMMANDS) next.shift();
  await env.SHARES.put(companionKey(id, "commands.json"), JSON.stringify(next), {
    httpMetadata: { contentType: "application/json" },
  });
  return json({ ok: true });
}

async function companionDelete(request, env, id) {
  if (!requireUploadSecret(request, env)) return json({ error: "Unauthorized" }, 401);
  await wipeCompanion(env, id);
  return json({ ok: true, id });
}

async function wipeCompanion(env, id) {
  await env.SHARES.delete(companionKey(id, "meta.json"));
  await env.SHARES.delete(companionKey(id, "status.json"));
  await env.SHARES.delete(companionKey(id, "commands.json"));
}

function companionPage(id) {
  const clean = String(id || "").replace(/[^a-zA-Z0-9]/g, "");
  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"/>
<meta name="theme-color" content="#0a0c10"/>
<meta name="apple-mobile-web-app-capable" content="yes"/>
<title>NotchPanel Companion</title>
<link rel="preconnect" href="https://fonts.googleapis.com"/>
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin/>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600&family=Outfit:wght@500;600;700&display=swap" rel="stylesheet"/>
<style>
  :root {
    color-scheme: dark;
    --bg: #0a0c10;
    --panel: rgba(255,255,255,0.04);
    --line: rgba(255,255,255,0.08);
    --ink: #f4f6fa;
    --muted: #9aa3b2;
    --accent: #4d8ef0;
    --accent-2: #2563c6;
    --good: #3dd68c;
    --warn: #f0c674;
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; min-height: 100%; }
  body {
    font: 15px/1.45 Inter, system-ui, sans-serif;
    color: var(--ink);
    background:
      radial-gradient(700px 380px at 50% -12%, rgba(37, 99, 198, 0.28), transparent 60%),
      radial-gradient(520px 320px at 100% 18%, rgba(48, 180, 204, 0.12), transparent 55%),
      var(--bg);
    -webkit-font-smoothing: antialiased;
  }
  .top {
    padding: calc(18px + env(safe-area-inset-top)) 20px 10px;
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 16px;
    opacity: 0;
    animation: rise 0.5s ease forwards;
  }
  .brand {
    display: flex;
    flex-direction: column;
    gap: 4px;
  }
  .brand strong {
    font-family: Outfit, system-ui, sans-serif;
    font-size: 22px;
    font-weight: 600;
    letter-spacing: -0.04em;
  }
  .brand span { color: var(--muted); font-size: 13px; }
  .live {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    padding: 8px 12px;
    border-radius: 999px;
    background: var(--panel);
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 12px;
    font-weight: 600;
    letter-spacing: 0.02em;
    white-space: nowrap;
  }
  .live i {
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: var(--muted);
    display: block;
  }
  .live.on { color: var(--ink); }
  .live.on i {
    background: var(--good);
    box-shadow: 0 0 0 4px rgba(61, 214, 140, 0.18);
  }
  .live.warn { color: var(--warn); }
  .live.warn i { background: var(--warn); box-shadow: none; }
  .hint {
    margin: 0;
    padding: 0 20px 8px;
    color: var(--muted);
    font-size: 13px;
    opacity: 0;
    animation: rise 0.55s ease 0.06s forwards;
  }
  #list {
    padding: 8px 14px calc(28px + env(safe-area-inset-bottom));
    display: grid;
    gap: 10px;
    opacity: 0;
    animation: rise 0.6s ease 0.1s forwards;
  }
  .row {
    display: grid;
    grid-template-columns: 1fr auto;
    grid-template-areas: "name mute" "slider slider";
    gap: 10px 12px;
    padding: 16px;
    border-radius: 18px;
    background: linear-gradient(180deg, rgba(255,255,255,0.055), rgba(255,255,255,0.025));
    border: 1px solid var(--line);
  }
  .name { grid-area: name; min-width: 0; }
  .name strong {
    display: block;
    font-family: Outfit, system-ui, sans-serif;
    font-size: 16px;
    font-weight: 600;
    letter-spacing: -0.02em;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .name em {
    display: block;
    margin-top: 2px;
    font-style: normal;
    color: var(--muted);
    font-size: 12px;
    font-variant-numeric: tabular-nums;
  }
  .mute {
    grid-area: mute;
    align-self: start;
    border: 1px solid var(--line);
    background: rgba(255,255,255,0.04);
    color: var(--ink);
    border-radius: 999px;
    padding: 8px 12px;
    font: 600 12px Inter, system-ui, sans-serif;
    cursor: pointer;
  }
  .mute.is-on { color: var(--warn); border-color: rgba(240, 198, 116, 0.35); }
  .slider-wrap { grid-area: slider; }
  input[type=range] {
    -webkit-appearance: none;
    appearance: none;
    width: 100%;
    height: 28px;
    background: transparent;
    touch-action: none;
    margin: 0;
  }
  input[type=range]::-webkit-slider-runnable-track {
    height: 6px;
    border-radius: 999px;
    background: rgba(255,255,255,0.12);
  }
  input[type=range]::-webkit-slider-thumb {
    -webkit-appearance: none;
    width: 22px;
    height: 22px;
    margin-top: -8px;
    border-radius: 50%;
    background: linear-gradient(180deg, #7eb0ff, var(--accent-2));
    border: 2px solid #0a0c10;
    box-shadow: 0 4px 14px rgba(37, 99, 198, 0.45);
  }
  .empty {
    padding: 28px 18px;
    text-align: center;
    color: var(--muted);
    border: 1px dashed var(--line);
    border-radius: 18px;
  }
  @keyframes rise {
    from { opacity: 0; transform: translateY(10px); }
    to { opacity: 1; transform: none; }
  }
  @media (prefers-reduced-motion: reduce) {
    .top, .hint, #list { animation: none; opacity: 1; transform: none; }
  }
</style>
</head>
<body>
  <header class="top">
    <div class="brand">
      <strong><img src="/media/icon.png?v=3" width="28" height="28" alt="" style="display:inline-block;vertical-align:-6px;margin-right:8px;border-radius:7px"/>NotchPanel</strong>
      <span>Companion</span>
    </div>
    <div class="live" id="live"><i></i><span>Connecting</span></div>
  </header>
  <p class="hint">Volume stays on your Mac. Drag a slider — it follows.</p>
  <div id="list"></div>
<script>
  const id = ${JSON.stringify(clean)};
  const live = document.getElementById('live');
  const liveText = live.querySelector('span');
  const rows = new Map();
  let dragging = null;
  let refreshInFlight = false;

  function setLive(kind, text) {
    live.className = 'live' + (kind ? ' ' + kind : '');
    liveText.textContent = text;
  }

  async function sendCommand(body) {
    try {
      await fetch('/api/companion/session/' + id + '/command', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(body),
        keepalive: true
      });
    } catch (_) {}
  }

  function throttle(fn, ms) {
    let last = 0;
    let timer = null;
    let pending = null;
    return (value) => {
      pending = value;
      const now = Date.now();
      const wait = ms - (now - last);
      if (wait <= 0) {
        last = now;
        const arg = pending;
        pending = null;
        fn(arg);
        return;
      }
      if (timer) return;
      timer = setTimeout(() => {
        timer = null;
        last = Date.now();
        const arg = pending;
        pending = null;
        if (arg != null) fn(arg);
      }, wait);
    };
  }

  function pct(v) { return Math.round((Number(v) || 0) * 100) + '%'; }

  async function refresh() {
    if (refreshInFlight) return;
    refreshInFlight = true;
    try {
      const res = await fetch('/api/companion/session/' + id + '/status', { cache: 'no-store' });
      const data = await res.json();
      if (!res.ok) {
        setLive('warn', 'Ended');
        document.getElementById('list').innerHTML = '<div class="empty">Session ended. Open Companion on the Mac again.</div>';
        rows.clear();
        return;
      }
      setLive(data.online ? 'on' : 'warn', data.online ? 'Live' : 'Waiting');
      render(data);
    } catch (_) {
      setLive('warn', 'Offline');
    } finally {
      refreshInFlight = false;
    }
  }

  function render(data) {
    const list = document.getElementById('list');
    const wanted = ['system'].concat((data.apps || []).map((app) => app.id));
    for (const key of [...rows.keys()]) {
      if (!wanted.includes(key)) {
        rows.get(key).el.remove();
        rows.delete(key);
      }
    }
    if (!wanted.length) {
      list.innerHTML = '<div class="empty">Nothing is playing yet.</div>';
      return;
    }
    ensureRow('system', 'System', null, data.system, data.systemMuted, list);
    for (const app of data.apps || []) {
      ensureRow(app.id, app.name, app.id, app.volume, app.muted, list);
    }
  }

  function ensureRow(key, name, appId, volume, muted, list) {
    let row = rows.get(key);
    if (!row) {
      const el = document.createElement('div');
      el.className = 'row';
      el.innerHTML = '<div class="name"><strong></strong><em></em></div><button class="mute" type="button"></button><div class="slider-wrap"><input type="range" min="0" max="1" step="0.01"/></div>';
      const btn = el.querySelector('button');
      const slider = el.querySelector('input');
      const level = el.querySelector('em');
      const sendVolume = throttle((value) => {
        level.textContent = pct(value);
        sendCommand(appId
          ? { type: 'volume', id: appId, volume: value }
          : { type: 'volume', system: value });
      }, 60);
      btn.onclick = () => {
        sendCommand(appId ? { type: 'mute', id: appId } : { type: 'mute', system: true });
        setTimeout(refresh, 100);
      };
      const markDrag = () => { dragging = key; };
      const clearDrag = () => {
        if (dragging === key) dragging = null;
        sendVolume(+slider.value);
      };
      slider.addEventListener('pointerdown', markDrag);
      slider.addEventListener('touchstart', markDrag, { passive: true });
      slider.addEventListener('pointerup', clearDrag);
      slider.addEventListener('touchend', clearDrag);
      slider.addEventListener('change', clearDrag);
      slider.addEventListener('input', () => {
        dragging = key;
        sendVolume(+slider.value);
      });
      row = { el, btn, slider, level, nameEl: el.querySelector('strong') };
      rows.set(key, row);
      list.appendChild(el);
    }
    row.nameEl.textContent = name;
    row.btn.textContent = muted ? 'Unmute' : 'Mute';
    row.btn.classList.toggle('is-on', !!muted);
    if (dragging !== key) {
      const next = String(volume ?? 1);
      if (row.slider.value !== next) row.slider.value = next;
      row.level.textContent = pct(volume);
    }
  }

  refresh();
  setInterval(refresh, 700);
</script>
</body>
</html>`;
  return new Response(html, {
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
  });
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
