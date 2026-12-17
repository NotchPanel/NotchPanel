/**
 * NotchPanel site + password-gated worldwide file shares (R2)
 * + public companion relay (Mac polls outbound; phone uses HTTPS).
 *
 * POST /api/share/upload - multipart: file, password, days?, emails?
 * DELETE /api/share/:id - wipe meta + file from R2 (upload secret)
 * GET /t/:id - unlock page
 * POST /api/share/unlock - { id, password } → short-lived download token
 * GET /api/share/download/:id?token= - streams file from R2
 *
 * POST /api/companion/session - Mac creates public companion session
 * PUT /api/companion/session/:id/status - Mac pushes mixer status
 * GET /api/companion/session/:id/commands - Mac drains phone commands
 * GET /api/companion/session/:id/status - Phone reads mixer status
 * POST /api/companion/session/:id/command - Phone enqueues volume/mute
 * DELETE /api/companion/session/:id - Mac ends session
 * GET /c/:id - public companion page
 *
 * Everything else → static site assets.
 *
 * Optional recipient emails are sent via Zoho Mail (India DC) from
 * noreply@notchpanel.com (ZOHO_FROM). Requires Worker secrets:
 * ZOHO_CLIENT_ID, ZOHO_CLIENT_SECRET, ZOHO_REFRESH_TOKEN
 * and optional ZOHO_ACCOUNT_ID (auto-resolved when missing).
 *
 * POST /mcp - MCP server (Streamable HTTP): product info + Mac volume via Companion session
 * POST /api/enterprise - site contact form → sales@notchpanel.com via Zoho
 *
 * License delivery (Polar):
 * GET /activate?checkout_id= - post-checkout page that shows the license key
 * GET /api/license/from-checkout?checkout_id= - JSON { key, email, status }
 * POST /api/polar/webhook - order.paid / benefit_grant.* → Zoho email with key
 * Secrets: POLAR_ACCESS_TOKEN, POLAR_WEBHOOK_SECRET (+ existing Zoho secrets)
 */

import { handleMcp } from "./mcp.js";

const encoder = new TextEncoder();
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MAX_EMAILS = 10;
const COMPANION_TTL_MS = 4 * 60 * 60 * 1000;
const COMPANION_MAX_COMMANDS = 40;
/** Free worldwide Share: 10 MB pool and 10 MB max file. */
const FREE_POOL_BYTES = 10 * 1024 * 1024;
/** Paid worldwide Share: 2 GB pool; no separate file cap beyond the pool. */
const PAID_POOL_BYTES = 2 * 1024 * 1024 * 1024;
const ACCOUNT_ID_RE = /^[a-zA-Z0-9_-]{8,128}$/;

export default {
 async fetch(request, env, ctx) {
 const url = new URL(request.url);
 const path = url.pathname;

 try {
 if (path === "/.well-known/mcp-registry-auth") {
  return new Response("v=MCPv1; k=ed25519; p=d939G6aPNusZifWMzA+7QV/DPfljbYi1MDDfGgQVC5g=", { headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=300" } });
 }
 if (path === "/mcp" || path === "/mcp/") {
 return await handleMcp(request, env, {
 readCompanionMeta,
 companionKey,
 commandTargetKey,
 maxCommands: COMPANION_MAX_COMMANDS,
 });
 }
 if (path === "/api/enterprise" && request.method === "POST") {
 return await enterpriseInquiry(request, env);
 }
 if (path === "/api/enterprise" && request.method === "OPTIONS") {
 return new Response(null, {
 status: 204,
 headers: {
 "access-control-allow-origin": "*",
 "access-control-allow-methods": "POST, OPTIONS",
 "access-control-allow-headers": "content-type",
 "access-control-max-age": "86400",
 },
 });
 }
 if ((path === "/activate" || path === "/activate/") && request.method === "GET") {
 return activatePage(url);
 }
 if (path === "/api/license/from-checkout" && request.method === "GET") {
 return await licenseFromCheckout(url, env);
 }
 if (path === "/api/polar/webhook" && request.method === "POST") {
 return await polarWebhook(request, env, ctx);
 }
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

 // Legacy zip download URLs → DMG
 if (
 (request.method === "GET" || request.method === "HEAD") &&
 (path === "/NotchPanel.zip" || path === "/MacSound.zip")
 ) {
 const url = new URL(request.url);
 url.pathname = "/NotchPanel.dmg";
 return Response.redirect(url.toString(), 302);
 }

 // Retired Explore marketing pages
 if (request.method === "GET" || request.method === "HEAD") {
 const exploreRedirects = {
 "/explore": "/",
 "/explore/": "/",
 "/explore/products": "/",
 "/explore/products/": "/",
 "/explore/advertising": "/legal/advertising",
 "/explore/advertising/": "/legal/advertising",
 "/explore/accessibility": "/accessibility",
 "/explore/accessibility/": "/accessibility",
 };
 const dest = exploreRedirects[path];
 if (dest) {
 const url = new URL(request.url);
 url.pathname = dest;
 return Response.redirect(url.toString(), 301);
 }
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

 const form = await request.formData();
 const file = form.get("file");
 const password = String(form.get("password") || "");
 const days = Math.min(30, Math.max(1, Number(form.get("days") || 7)));
 const emails = parseEmails(form.get("emails"));
 const tier = normalizeTier(form.get("tier") || request.headers.get("x-notchpanel-tier"));
 const accountId = normalizeAccountId(
 form.get("account") || request.headers.get("x-notchpanel-account")
 );
 const limits = tierLimits(tier);
 // Paid ceiling env still clamps absolute max (defaults to paid pool).
 const paidCeiling = Number(env.MAX_BYTES || PAID_POOL_BYTES);
 const maxFile = tier === "paid" ? Math.min(limits.maxFile, paidCeiling) : limits.maxFile;

 if (!(file instanceof File)) return json({ error: "file required" }, 400);
 if (password.length < 4) return json({ error: "password must be at least 4 characters" }, 400);
 if (!accountId) {
 return json({ error: "account required", code: "account_required" }, 400);
 }
 if (file.size <= 0) {
 return json({ error: "file must be at least 1 byte", code: "file_too_small" }, 400);
 }
 if (file.size > maxFile) {
 return json(
 {
 error: `File is too large for ${tier} Share (max ${formatBytes(maxFile)}).`,
 code: "file_too_large",
 tier,
 limit: maxFile,
 pool: limits.pool,
 size: file.size,
 },
 400
 );
 }

 const quota = await readQuota(env, accountId);
 await purgeExpiredQuotaEntries(env, quota);
 const used = quotaUsedBytes(quota);
 const remaining = Math.max(0, limits.pool - used);
 if (file.size > remaining) {
 return json(
 {
 error: `Worldwide Share storage is full (${formatBytes(used)} of ${formatBytes(limits.pool)} used). Delete a link or upgrade.`,
 code: "quota_exceeded",
 tier,
 limit: limits.pool,
 used,
 remaining,
 size: file.size,
 },
 400
 );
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
 accountId,
 tier,
 };

 await env.SHARES.put(`transfers/${id}/meta.json`, JSON.stringify(meta), {
 httpMetadata: { contentType: "application/json" },
 });
 await env.SHARES.put(`transfers/${id}/file`, file.stream(), {
 httpMetadata: {
 contentType: file.type || "application/octet-stream",
 contentDisposition: `attachment; filename="${fileName.replace(/"/g, "")}"`,
 },
 customMetadata: { fileName, accountId, tier },
 });

 quota.transfers = quota.transfers || [];
 quota.transfers.push({ id, size: file.size, expiresAt });
 await writeQuota(env, accountId, quota);

 const base = (env.PUBLIC_BASE || new URL(request.url).origin).replace(/\/$/, "");
 const shareURL = `${base}/t/${id}`;
 const usedAfter = used + file.size;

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
 tier,
 pool: limits.pool,
 used: usedAfter,
 remaining: Math.max(0, limits.pool - usedAfter),
 emailed,
 emailErrors,
 });
}

function normalizeTier(raw) {
 return String(raw || "").trim().toLowerCase() === "paid" ? "paid" : "free";
}

function normalizeAccountId(raw) {
 const id = String(raw || "").trim();
 if (!ACCOUNT_ID_RE.test(id)) return "";
 return id;
}

function tierLimits(tier) {
 if (tier === "paid") {
 return { maxFile: PAID_POOL_BYTES, pool: PAID_POOL_BYTES };
 }
 return { maxFile: FREE_POOL_BYTES, pool: FREE_POOL_BYTES };
}

function quotaKey(accountId) {
 return `quota/${accountId}.json`;
}

async function readQuota(env, accountId) {
 const obj = await env.SHARES.get(quotaKey(accountId));
 if (!obj) return { accountId, transfers: [] };
 try {
 const data = await obj.json();
 return {
 accountId,
 transfers: Array.isArray(data?.transfers) ? data.transfers : [],
 };
 } catch {
 return { accountId, transfers: [] };
 }
}

async function writeQuota(env, accountId, quota) {
 const payload = {
 accountId,
 transfers: (quota.transfers || []).map((t) => ({
 id: t.id,
 size: Number(t.size) || 0,
 expiresAt: Number(t.expiresAt) || 0,
 })),
 updatedAt: Date.now(),
 };
 await env.SHARES.put(quotaKey(accountId), JSON.stringify(payload), {
 httpMetadata: { contentType: "application/json" },
 });
}

function quotaUsedBytes(quota) {
 const now = Date.now();
 return (quota.transfers || []).reduce((sum, t) => {
 if (!t || Number(t.expiresAt) <= now) return sum;
 return sum + (Number(t.size) || 0);
 }, 0);
}

async function purgeExpiredQuotaEntries(env, quota) {
 const now = Date.now();
 const kept = [];
 for (const t of quota.transfers || []) {
 if (!t?.id) continue;
 if (Number(t.expiresAt) > now) {
 kept.push(t);
 continue;
 }
 // Drop expired tracking; file wipe is best-effort when unlock/download hits expiry.
 }
 quota.transfers = kept;
}

async function removeFromQuota(env, accountId, transferId) {
 if (!accountId || !transferId) return;
 const quota = await readQuota(env, accountId);
 const before = quota.transfers?.length || 0;
 quota.transfers = (quota.transfers || []).filter((t) => t.id !== transferId);
 if (quota.transfers.length !== before) {
 await writeQuota(env, accountId, quota);
 }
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
 const aboutURL = `${base}/`;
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
 `About NotchPanel: ${aboutURL}`,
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
 <img src="https://notchpanel.com/media/icon.png?v=6" width="40" height="40" alt="NotchPanel" style="display:block;border:0;border-radius:10px;margin:0 auto 18px;"/>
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

async function zohoSendMail(accessToken, accountId, { from, to, subject, text, html, replyTo }) {
 const payload = {
 fromAddress: from,
 toAddress: to,
 subject,
 content: html || text || "",
 mailFormat: html ? "html" : "plaintext",
 askReceipt: "no",
 };
 if (replyTo) payload.replyTo = replyTo;
 const res = await fetch(`https://mail.zoho.in/api/accounts/${accountId}/messages`, {
 method: "POST",
 headers: {
 Authorization: `Zoho-oauthtoken ${accessToken}`,
 "content-type": "application/json",
 },
 body: JSON.stringify(payload),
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
 const safeId = escapeHtml(clean);
 const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<meta name="theme-color" content="#000000"/>
<meta name="robots" content="noindex,nofollow"/>
<title>NotchPanel · Download</title>
<link rel="icon" type="image/png" sizes="48x48" href="/media/favicon-48.png?v=7"/>
<link rel="icon" type="image/png" sizes="32x32" href="/media/favicon-32.png?v=7"/>
<link rel="icon" href="/media/icon.png?v=7"/>
<link rel="preconnect" href="https://fonts.googleapis.com"/>
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin/>
<link href="https://fonts.googleapis.com/css2?family=Inter:ital,wght@0,400;0,500;0,600;0,700;1,400&family=Plus+Jakarta+Sans:wght@500;600;700;800&display=swap" rel="stylesheet"/>
<style>
 :root {
 color-scheme: dark;
 --bg: #000000;
 --ink: #ffffff;
 --muted: rgba(255,255,255,0.55);
 --muted-2: rgba(255,255,255,0.4);
 --line: rgba(255,255,255,0.08);
 --line-strong: rgba(255,255,255,0.14);
 --panel: #242424;
 --panel-soft: #141414;
 --link: #7eb6ff;
 --bad: #f87171;
 --ok: #4CBB5E;
 --display: "Plus Jakarta Sans", Inter, system-ui, sans-serif;
 --footer: #000000;
 }
 * { box-sizing: border-box; }
 html { scroll-behavior: smooth; }
 html, body { margin: 0; min-height: 100%; }
 body {
 font: 15px/1.5 Inter, system-ui, sans-serif;
 color: var(--ink);
 background: var(--bg);
 -webkit-font-smoothing: antialiased;
 display: flex;
 flex-direction: column;
 min-height: 100vh;
 }
 a { color: var(--link); text-decoration: none; }
 a:hover { color: #a8cfff; text-decoration: underline; }
 img { display: block; max-width: 100%; }

 .topbar-wrap {
 position: sticky;
 top: 0;
 z-index: 40;
 background: rgba(0,0,0,0.82);
 backdrop-filter: blur(16px);
 border-bottom: 1px solid var(--line);
 }
 .topbar-line {
 height: 1px;
 background: linear-gradient(90deg,#ff7438,#f5a623,#4CBB5E,#3b82f6,#9D7BF5,#ff7438);
 }
 .topbar {
 display: flex;
 align-items: center;
 justify-content: space-between;
 gap: 16px;
 width: min(1120px, calc(100% - 40px));
 margin: 0 auto;
 padding: 14px 0;
 }
 .brand {
 display: inline-flex;
 align-items: center;
 text-decoration: none;
 color: #fff;
 }
 .brand:hover { text-decoration: none; color: #fff; }
 .brand img {
 height: 32px;
 width: auto;
 object-fit: contain;
 object-position: left center;
 }
 .nav {
 display: flex;
 align-items: center;
 gap: 8px 20px;
 font-size: 13px;
 font-weight: 500;
 color: rgba(255,255,255,0.55);
 }
 .nav a { color: inherit; text-decoration: none; }
 .nav a:hover { color: #fff; text-decoration: none; }
 .btn {
 display: inline-flex;
 align-items: center;
 justify-content: center;
 gap: 6px;
 border-radius: 999px;
 padding: 8px 16px;
 font-weight: 600;
 font-size: 13px;
 border: 0;
 background: #fff;
 color: #000;
 text-decoration: none;
 cursor: pointer;
 font-family: inherit;
 transition: background 0.15s ease;
 }
 .btn:hover { background: rgba(255,255,255,0.9); text-decoration: none; color: #000; }
 .nav a.btn, .nav a.btn:hover { color: #000; background: #fff; }
 .btn:disabled { opacity: 0.65; cursor: wait; }

 .page {
 flex: 1;
 width: min(960px, calc(100% - 40px));
 margin: 0 auto;
 padding: 48px 0 64px;
 }
 .hero {
 text-align: center;
 margin: 0 auto 36px;
 max-width: 560px;
 }
 .hero h1 {
 margin: 0 0 10px;
 font-family: var(--display);
 font-size: clamp(1.85rem, 4vw, 2.5rem);
 letter-spacing: -0.04em;
 line-height: 1.1;
 font-weight: 700;
 color: #fff;
 }
 .hero p {
 margin: 0;
 color: rgba(255,255,255,0.65);
 font-size: 15px;
 }

 .layout {
 display: grid;
 grid-template-columns: minmax(0, 1fr) minmax(0, 1.05fr);
 gap: 28px;
 align-items: start;
 }
 .panel {
 background: var(--panel);
 border: 1px solid var(--line-strong);
 border-radius: 20px;
 box-shadow: inset 0 1px 0 rgba(255,255,255,0.06);
 overflow: hidden;
 }
 .details {
 padding: 28px 26px;
 }
 .details h2 {
 margin: 0 0 6px;
 font-family: var(--display);
 font-size: 1.15rem;
 letter-spacing: -0.02em;
 font-weight: 700;
 color: #fff;
 }
 .details .lede {
 margin: 0 0 22px;
 color: var(--muted);
 font-size: 14px;
 }
 .facts {
 display: grid;
 gap: 0;
 border-top: 1px solid var(--line);
 }
 .fact {
 display: grid;
 grid-template-columns: 120px minmax(0, 1fr);
 gap: 12px;
 padding: 14px 0;
 border-bottom: 1px solid var(--line);
 font-size: 14px;
 }
 .fact:last-child { border-bottom: 0; }
 .fact dt {
 margin: 0;
 color: var(--muted);
 font-weight: 500;
 }
 .fact dd {
 margin: 0;
 color: #fff;
 font-weight: 500;
 word-break: break-word;
 }
 .fact dd.mono {
 font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
 font-size: 12.5px;
 letter-spacing: 0.02em;
 color: rgba(255,255,255,0.78);
 }
 .help-links {
 margin-top: 22px;
 display: flex;
 flex-wrap: wrap;
 gap: 10px 18px;
 font-size: 13px;
 }
 .help-links a { color: var(--muted); text-decoration: none; }
 .help-links a:hover { color: #fff; }

 .preview-art {
 aspect-ratio: 16 / 11;
 display: grid;
 place-items: center;
 background:
 radial-gradient(120% 80% at 18% 0%, rgba(255,116,56,0.28), transparent 55%),
 radial-gradient(100% 70% at 100% 100%, rgba(59,130,246,0.22), transparent 50%),
 #1a1a1a;
 color: rgba(255,255,255,0.85);
 }
 .preview-art .ext {
 margin-top: 10px;
 font-size: 13px;
 font-weight: 700;
 letter-spacing: 0.08em;
 color: rgba(255,255,255,0.45);
 }
 .file-row {
 display: flex;
 align-items: flex-start;
 gap: 14px;
 padding: 18px 20px;
 border-top: 1px solid var(--line-strong);
 border-bottom: 1px solid var(--line-strong);
 }
 .file-icon {
 flex: 0 0 auto;
 width: 44px;
 height: 44px;
 border-radius: 12px;
 background: rgba(255,255,255,0.06);
 border: 1px solid var(--line);
 display: grid;
 place-items: center;
 color: rgba(255,255,255,0.7);
 }
 .file-meta { min-width: 0; flex: 1; }
 .file-meta strong {
 display: block;
 font-size: 15px;
 font-weight: 600;
 letter-spacing: -0.01em;
 word-break: break-word;
 color: #fff;
 }
 .file-meta span {
 display: block;
 margin-top: 4px;
 color: var(--muted);
 font-size: 13px;
 }
 .unlock {
 padding: 20px;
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
 border: 1px solid var(--line-strong);
 border-radius: 12px;
 padding: 12px 14px;
 font: inherit;
 background: rgba(255,255,255,0.04);
 color: #fff;
 outline: none;
 }
 input::placeholder { color: rgba(255,255,255,0.35); }
 input:focus {
 border-color: rgba(255,255,255,0.35);
 box-shadow: 0 0 0 3px rgba(255,116,56,0.18);
 }
 .eye {
 border: 1px solid var(--line-strong);
 background: rgba(255,255,255,0.04);
 border-radius: 12px;
 width: 46px;
 height: 46px;
 color: var(--muted);
 cursor: pointer;
 flex: 0 0 auto;
 }
 .eye:hover { background: rgba(255,255,255,0.08); color: #fff; }
 .actions {
 margin-top: 14px;
 display: flex;
 flex-direction: column;
 gap: 10px;
 }
 .go {
 border: 0;
 border-radius: 12px;
 padding: 12px 18px;
 background: #fff;
 color: #000;
 font: 600 14px Inter, system-ui, sans-serif;
 cursor: pointer;
 display: inline-flex;
 align-items: center;
 justify-content: center;
 gap: 8px;
 width: 100%;
 transition: background 0.15s ease;
 }
 .go:hover { background: rgba(255,255,255,0.9); }
 .go:disabled { opacity: 0.65; cursor: wait; }
 .msg { min-height: 1.3em; margin-top: 10px; font-size: 13px; color: var(--muted); text-align: center; }
 .msg.err { color: var(--bad); }
 .msg.ok { color: var(--ok); }

 .gone {
 text-align: center;
 max-width: 520px;
 margin: 0 auto;
 padding: 48px 28px;
 background: var(--panel);
 border: 1px solid var(--line-strong);
 border-radius: 20px;
 box-shadow: inset 0 1px 0 rgba(255,255,255,0.06);
 }
 .gone h1 {
 margin: 0 0 10px;
 font-family: var(--display);
 font-size: clamp(1.6rem, 3.5vw, 2rem);
 letter-spacing: -0.03em;
 color: #fff;
 }
 .gone p { margin: 0 0 22px; color: var(--muted); }
 .gone .btn { margin: 0 auto; }

 .site-footer {
 background: var(--footer);
 color: rgba(255,255,255,0.55);
 padding: 56px 0 36px;
 font-size: 14px;
 border-top: 1px solid var(--line);
 margin-top: auto;
 }
 .site-footer a { color: rgba(255,255,255,0.55); text-decoration: none; }
 .site-footer a:hover { color: #fff; text-decoration: none; }
 .f-wrap { width: min(1120px, calc(100% - 48px)); margin: 0 auto; }
 .f-grid {
 display: grid;
 grid-template-columns: repeat(4, minmax(0, 1fr));
 gap: 28px;
 margin-bottom: 36px;
 }
 .f-grid h4 {
 margin: 0 0 12px;
 color: #fff;
 font-size: 11px;
 letter-spacing: 0.08em;
 text-transform: uppercase;
 font-weight: 700;
 }
 .f-grid a { display: block; margin: 0 0 8px; }
 #np-fluid-footer {
 width: 100%;
 background: #000;
 border-top: 1px solid var(--line);
 }
 .f-bottom {
 display: flex;
 flex-wrap: wrap;
 gap: 12px 18px;
 justify-content: space-between;
 align-items: center;
 margin-top: 28px;
 padding-top: 18px;
 border-top: 1px solid var(--line);
 font-size: 13px;
 }
 .f-bottom nav { display: flex; flex-wrap: wrap; gap: 12px 16px; }

 @media (max-width: 820px) {
 .layout { grid-template-columns: 1fr; gap: 20px; }
 .page { padding: 36px 0 48px; }
 .nav a:not(.btn) { display: none; }
 }
 @media (max-width: 640px) {
 .topbar { width: calc(100% - 32px); padding: 12px 0; }
 .brand img { height: 28px; }
 .page { width: calc(100% - 32px); padding: 28px 0 40px; }
 .details { padding: 22px 18px; }
 .fact { grid-template-columns: 1fr; gap: 4px; }
 .f-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 22px; }
 .f-wrap { width: calc(100% - 32px); }
 }
</style>
</head>
<body>
 <header class="topbar-wrap">
  <div class="topbar-line" aria-hidden="true"></div>
  <div class="topbar">
   <a class="brand" href="/" aria-label="NotchPanel home">
    <img src="/media/new-logo-with-text.png?v=2" height="32" width="156" alt="NotchPanel"/>
   </a>
   <nav class="nav" aria-label="Primary">
    <a href="/#features">Features</a>
    <a href="/#plans">Pricing</a>
    <a href="/help">Help</a>
    <a href="/legal/terms">Legal</a>
    ${expired ? `<a class="btn" href="/#hero">Install free</a>` : `<button class="btn" id="goTop" type="button">Download all</button>`}
   </nav>
  </div>
 </header>

 <main class="page">
  ${expired ? `
  <div class="gone">
   <h1>This transfer has ended.</h1>
   <p>Ask for a new NotchPanel share — links expire on purpose. Or install NotchPanel to send your own.</p>
   <a class="btn" href="/#hero">Install free</a>
  </div>` : `
  <div class="hero">
   <h1>Your transfer is ready</h1>
   <p>Enter the password from the sender, then download. Links expire on purpose.</p>
  </div>
  <div class="layout">
   <section class="panel details" aria-labelledby="transfer-details">
    <h2 id="transfer-details">Transfer details</h2>
    <p class="lede">Shared with NotchPanel Worldwide Share.</p>
    <dl class="facts">
     <div class="fact"><dt>Expires</dt><dd>in ${safeExpiresIn}</dd></div>
     <div class="fact"><dt>Contains</dt><dd>1 file</dd></div>
     <div class="fact"><dt>Size</dt><dd>${safeSize}</dd></div>
     <div class="fact"><dt>Protection</dt><dd>Password required</dd></div>
     <div class="fact"><dt>Transfer ID</dt><dd class="mono">${safeId}</dd></div>
    </dl>
    <div class="help-links">
     <a href="/help#share">How to download</a>
     <a href="${reportHref}">Report this transfer</a>
     <a href="mailto:support@notchpanel.com">Support</a>
    </div>
   </section>

   <section class="panel" aria-labelledby="download-panel">
    <div class="preview-art" aria-hidden="true">
     <div style="text-align:center">
      <svg width="56" height="56" viewBox="0 0 24 24" fill="none">
       <path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8l-5-5Z" stroke="currentColor" stroke-width="1.5"/>
       <path d="M14 3v5h5" stroke="currentColor" stroke-width="1.5"/>
      </svg>
      <div class="ext">${safeExt}</div>
     </div>
    </div>
    <div class="file-row">
     <div class="file-icon" aria-hidden="true">
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none">
       <path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8l-5-5Z" stroke="currentColor" stroke-width="1.5"/>
       <path d="M14 3v5h5" stroke="currentColor" stroke-width="1.5"/>
      </svg>
     </div>
     <div class="file-meta">
      <strong id="download-panel">${safeName}</strong>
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
     <div class="actions">
      <button class="go" id="go" type="submit">
       <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <path d="M12 3v12" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
        <path d="M7 11l5 5 5-5" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
        <path d="M4 19h16" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
       </svg>
       Download
      </button>
     </div>
     <div class="msg" id="msg" role="status"></div>
    </form>
   </section>
  </div>`}
 </main>

 <footer class="site-footer">
  <div class="f-wrap">
   <div class="f-grid">
    <div>
     <h4>Products</h4>
     <a href="/">Overview</a>
     <a href="/">NotchPanel</a>
     <a href="/#plans">Pricing</a>
     <a href="/#hero">Install free</a>
    </div>
    <div>
     <h4>Resources</h4>
     <a href="/help">Help Center</a>
     <a href="/accessibility">Accessibility</a>
     <a href="/report">Report a transfer</a>
     <a href="/help-emails">Email delivery</a>
    </div>
    <div>
     <h4>About</h4>
     <a href="/">Home</a>
     <a href="/enterprise">Enterprise</a>
     <a href="/legal/advertising">Advertising</a>
     <a href="https://github.com/NotchPanel/NotchPanel">GitHub</a>
    </div>
    <div>
     <h4>Legal</h4>
     <a href="/legal/terms">Terms</a>
     <a href="/legal/privacy">Privacy</a>
     <a href="/legal/privacy-choices">Privacy choices</a>
     <a href="/legal/principles-of-content-protection">Content protection</a>
    </div>
   </div>
   <div class="f-bottom">
    <div>©2026 NotchPanel</div>
    <nav>
     <a href="/legal/terms">Terms</a>
     <a href="/legal/privacy">Privacy</a>
     <a href="/legal/principles-of-content-protection">Content protection</a>
     <a href="${reportHref}">Report</a>
    </nav>
   </div>
  </div>
 </footer>
 <div id="np-fluid-footer"></div>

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
 <script src="/analytics.js?v=3" defer></script>
 <script src="/cookie-consent.js?v=2" defer></script>
 <script type="module">
  (async () => {
   try {
    const manifest = await fetch("/react/.vite/manifest.json", { cache: "no-store" }).then((r) => r.json());
    const entry = manifest["site-entry.html"] || Object.values(manifest).find((e) => e && e.isEntry);
    if (!entry || !entry.file) return;
    for (const href of entry.css || []) {
     const link = document.createElement("link");
     link.rel = "stylesheet";
     link.href = "/react/" + href;
     document.head.appendChild(link);
    }
    await import("/react/" + entry.file);
   } catch (_) {}
  })();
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
 await wipe(env, clean, meta);
 if (!meta) return json({ ok: true, id: clean, missing: true });
 return json({ ok: true, id: clean, fileName: meta.fileName || "" });
}

async function wipe(env, id, metaHint = null) {
 const meta = metaHint || (await readMeta(env, id));
 if (meta?.accountId) {
 await removeFromQuota(env, meta.accountId, id);
 }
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

/** Mac: one round-trip - push status and receive pending commands. */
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
 <strong><img src="/media/icon.png?v=6" width="28" height="28" alt="" style="display:inline-block;vertical-align:-6px;margin-right:8px;border-radius:7px"/>NotchPanel</strong>
 <span>Companion</span>
 </div>
 <div class="live" id="live"><i></i><span>Connecting</span></div>
 </header>
 <p class="hint">Volume stays on your Mac. Drag a slider - it follows.</p>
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

const ENTERPRISE_SEATS = new Set(["5-20", "21-50", "51-200", "200+"]);
const CHECKOUT_ID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function polarApiBase(env) {
 return String(env.POLAR_API_BASE || "https://api.polar.sh").replace(/\/$/, "");
}

function polarBenefitId(env) {
 return String(env.POLAR_BENEFIT_ID || "d4665e42-bf41-45cc-aa2e-2822c9ed929c");
}

function polarPortalUrl(env) {
 return String(env.POLAR_PORTAL_URL || "https://polar.sh/causq/portal");
}

async function polarFetch(env, path, init = {}) {
 const token = env.POLAR_ACCESS_TOKEN;
 if (!token) throw new Error("POLAR_ACCESS_TOKEN is not configured");
 const headers = new Headers(init.headers || {});
 headers.set("Authorization", `Bearer ${token}`);
 headers.set("Accept", "application/json");
 if (!headers.has("Polar-Version")) headers.set("Polar-Version", "2026-10");
 const res = await fetch(`${polarApiBase(env)}${path}`, { ...init, headers });
 const text = await res.text();
 let data = null;
 try {
 data = text ? JSON.parse(text) : null;
 } catch {
 data = { raw: text };
 }
 return { ok: res.ok, status: res.status, data };
}

function activatePage(url) {
 const checkoutId = String(url.searchParams.get("checkout_id") || "").trim();
 const html = `<!doctype html>
<html lang="en">
<head>
 <meta charset="utf-8" />
 <meta name="viewport" content="width=device-width, initial-scale=1" />
 <title>Your NotchPanel license</title>
 <link rel="icon" href="/media/icon.png" />
 <style>
 :root { color-scheme: light; --ink:#161616; --muted:#676767; --line:#e8e8e8; --bg:#f1f1f1; --card:#fff; --accent:#2563c6; }
 * { box-sizing: border-box; }
 body { margin:0; min-height:100vh; background:var(--bg); color:var(--ink); font-family: Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, Helvetica, Arial, sans-serif; }
 main { max-width:560px; margin:0 auto; padding:48px 20px 64px; }
 .logo { display:flex; align-items:center; gap:10px; text-decoration:none; color:inherit; margin-bottom:28px; }
 .logo img { width:28px; height:28px; border-radius:7px; }
 .logo span { font-weight:650; letter-spacing:-0.02em; }
 .card { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:28px; }
 h1 { margin:0 0 8px; font-size:1.55rem; letter-spacing:-0.03em; }
 p { margin:0 0 14px; line-height:1.5; color:var(--muted); }
 .keybox { margin:18px 0; padding:16px; border-radius:12px; background:#f7f8fa; border:1px dashed #cfd6e0; font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; font-size:0.95rem; word-break:break-all; color:var(--ink); }
 .actions { display:flex; flex-wrap:wrap; gap:10px; margin-top:18px; }
 button, .btn { appearance:none; border:0; border-radius:10px; padding:11px 16px; font:inherit; font-weight:600; cursor:pointer; text-decoration:none; display:inline-flex; align-items:center; justify-content:center; }
 .primary { background:var(--accent); color:#fff; }
 .ghost { background:#fff; color:var(--ink); border:1px solid var(--line); }
 .status { min-height:1.4em; font-size:0.92rem; }
 .err { color:#b42318; }
 </style>
</head>
<body>
 <main>
 <a class="logo" href="/"><img src="/media/icon.png" alt="" /><span>NotchPanel</span></a>
 <div class="card">
 <h1>You're licensed</h1>
 <p id="lead">Thanks for buying NotchPanel. Your license key is below - we also emailed it to you.</p>
 <p class="status" id="status">Looking up your key…</p>
 <div class="keybox" id="keybox" hidden></div>
 <div class="actions">
 <button type="button" class="primary" id="copy" hidden>Copy key</button>
 <a class="btn ghost" href="/NotchPanel.dmg?v=licensed">Download NotchPanel</a>
 <a class="btn ghost" href="${escapeHtml(String(url.origin))}/#activate">Open activate help</a>
 </div>
 </div>
 </main>
 <script>
 const checkoutId = ${JSON.stringify(checkoutId)};
 const statusEl = document.getElementById('status');
 const keybox = document.getElementById('keybox');
 const copyBtn = document.getElementById('copy');
 const lead = document.getElementById('lead');
 let key = '';
 let tries = 0;
 async function load() {
 if (!checkoutId) {
 statusEl.textContent = 'Missing checkout id. Open the link from your purchase confirmation, or check your email.';
 statusEl.classList.add('err');
 return;
 }
 tries += 1;
 try {
 const res = await fetch('/api/license/from-checkout?checkout_id=' + encodeURIComponent(checkoutId), { cache: 'no-store' });
 const data = await res.json().catch(() => ({}));
 if (res.ok && data.key) {
 key = data.key;
 keybox.hidden = false;
 keybox.textContent = key;
 copyBtn.hidden = false;
 statusEl.textContent = data.email ? ('Issued for ' + data.email) : 'Ready to activate in the app.';
 statusEl.classList.remove('err');
 if (data.emailed === false) {
 lead.textContent = 'Thanks for buying NotchPanel. Copy your key below. If email is delayed, this page is the source of truth.';
 }
 return;
 }
 if (data.status === 'pending' || res.status === 202) {
 statusEl.textContent = 'Payment received - issuing your key…';
 if (tries < 40) setTimeout(load, 1500);
 else {
 statusEl.textContent = 'Still issuing. Check your email, or open the Polar customer portal.';
 statusEl.classList.add('err');
 }
 return;
 }
 statusEl.textContent = data.error || 'Could not load this checkout.';
 statusEl.classList.add('err');
 } catch (err) {
 statusEl.textContent = 'Network error loading your key.';
 statusEl.classList.add('err');
 if (tries < 20) setTimeout(load, 2000);
 }
 }
 copyBtn.addEventListener('click', async () => {
 try {
 await navigator.clipboard.writeText(key);
 copyBtn.textContent = 'Copied';
 setTimeout(() => { copyBtn.textContent = 'Copy key'; }, 1500);
 } catch {
 copyBtn.textContent = 'Select the key above';
 }
 });
 load();
 </script>
</body>
</html>`;
 return new Response(html, {
 headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
 });
}

async function licenseFromCheckout(url, env) {
 const checkoutId = String(url.searchParams.get("checkout_id") || "").trim();
 if (!CHECKOUT_ID_RE.test(checkoutId)) {
 return json({ error: "Valid checkout_id required" }, 400);
 }

 // Prefer cached fulfillment (filled by webhook) for instant page load.
 const cached = await readLicenseFulfillment(env, checkoutId);
 if (cached?.key) {
 return json({
 ok: true,
 key: cached.key,
 email: cached.email || null,
 status: "ready",
 emailed: Boolean(cached.emailedAt),
 source: "cache",
 });
 }

 try {
 const resolved = await resolveLicenseForCheckout(env, checkoutId);
 if (resolved.pending) {
 return json({ ok: true, status: "pending", email: resolved.email || null }, 202);
 }
 if (resolved.error) {
 return json({ error: resolved.error }, resolved.status || 404);
 }
 if (resolved.checkoutId && resolved.key) {
 await writeLicenseFulfillment(env, {
 checkoutId: resolved.checkoutId,
 orderId: resolved.orderId || null,
 customerId: resolved.customerId || null,
 email: resolved.email || null,
 key: resolved.key,
 licenseKeyId: resolved.licenseKeyId || null,
 });
 }
 return json({
 ok: true,
 key: resolved.key,
 email: resolved.email || null,
 status: "ready",
 source: "polar",
 });
 } catch (err) {
 return json({ error: String(err?.message || err) }, 502);
 }
}

async function resolveLicenseForCheckout(env, checkoutId) {
 const checkoutRes = await polarFetch(env, `/v1/checkouts/${checkoutId}`);
 if (checkoutRes.status === 404) return { error: "Checkout not found", status: 404 };
 if (!checkoutRes.ok) {
 const detail = checkoutRes.data?.detail || checkoutRes.data?.error;
 const detailText = Array.isArray(detail)
 ? detail.map((d) => d?.msg || JSON.stringify(d)).join("; ")
 : typeof detail === "object" && detail
 ? JSON.stringify(detail)
 : detail;
 const notFound =
 checkoutRes.status === 422 ||
 /not found|uuid/i.test(String(detailText || ""));
 return {
 error: detailText || `Polar checkout HTTP ${checkoutRes.status}`,
 status: notFound ? 404 : 502,
 };
 }
 const checkout = checkoutRes.data || {};
 const email = checkout.customer_email || checkout.customer?.email || null;
 const customerId = checkout.customer_id || checkout.customer?.id || null;
 const status = checkout.status;
 if (status && status !== "succeeded" && status !== "confirmed") {
 return { pending: true, email, status };
 }
 if (!customerId) return { pending: true, email };

 const benefitId = polarBenefitId(env);
 const keysRes = await polarFetch(
 env,
 `/v1/license-keys/?customer_id=${encodeURIComponent(customerId)}&benefit_id=${encodeURIComponent(benefitId)}&limit=10`,
 );
 if (!keysRes.ok) {
 return { error: keysRes.data?.detail || `Polar license-keys HTTP ${keysRes.status}`, status: 502 };
 }
 const items = Array.isArray(keysRes.data?.items) ? keysRes.data.items : [];
 const granted = items
 .filter((k) => k && k.status === "granted" && k.key)
 .sort((a, b) => String(b.created_at || "").localeCompare(String(a.created_at || "")));
 if (!granted.length) return { pending: true, email, customerId };

 const top = granted[0];
 return {
 key: top.key,
 email,
 customerId,
 checkoutId,
 orderId: checkout.order_id || null,
 licenseKeyId: top.id || null,
 };
}

async function resolveLicenseFromGrant(env, grant) {
 const props = grant?.properties || {};
 const licenseKeyId = props.license_key_id || null;
 const customerId = grant?.customer_id || grant?.customer?.id || null;
 const email =
 grant?.customer?.email ||
 grant?.member?.email ||
 null;
 const benefitId = grant?.benefit_id || grant?.benefit?.id || null;
 if (benefitId && benefitId !== polarBenefitId(env)) {
 return { skip: true, reason: "other_benefit" };
 }
 if (!grant?.is_granted && !grant?.granted_at) {
 return { pending: true, email, customerId };
 }
 if (licenseKeyId) {
 const keyRes = await polarFetch(env, `/v1/license-keys/${licenseKeyId}`);
 if (keyRes.ok && keyRes.data?.key) {
 return {
 key: keyRes.data.key,
 email: email || keyRes.data.customer?.email || null,
 customerId: customerId || keyRes.data.customer_id || null,
 licenseKeyId,
 orderId: grant.order_id || null,
 };
 }
 }
 if (customerId) {
 const keysRes = await polarFetch(
 env,
 `/v1/license-keys/?customer_id=${encodeURIComponent(customerId)}&benefit_id=${encodeURIComponent(polarBenefitId(env))}&limit=5`,
 );
 const items = Array.isArray(keysRes.data?.items) ? keysRes.data.items : [];
 const top = items.find((k) => k?.status === "granted" && k.key) || items[0];
 if (top?.key) {
 return {
 key: top.key,
 email: email || top.customer?.email || null,
 customerId,
 licenseKeyId: top.id || null,
 orderId: grant.order_id || null,
 };
 }
 }
 return { pending: true, email, customerId };
}

async function resolveLicenseFromOrder(env, order) {
 const customerId = order?.customer_id || order?.customer?.id || null;
 const email = order?.customer?.email || order?.user?.email || null;
 const checkoutId = order?.checkout_id || null;
 if (checkoutId) {
 const fromCheckout = await resolveLicenseForCheckout(env, checkoutId);
 if (fromCheckout.key) return { ...fromCheckout, orderId: order.id || null };
 if (fromCheckout.pending) return { pending: true, email, customerId, checkoutId };
 }
 if (!customerId) return { pending: true, email, checkoutId };
 const keysRes = await polarFetch(
 env,
 `/v1/license-keys/?customer_id=${encodeURIComponent(customerId)}&benefit_id=${encodeURIComponent(polarBenefitId(env))}&limit=5`,
 );
 const items = Array.isArray(keysRes.data?.items) ? keysRes.data.items : [];
 const top = items.find((k) => k?.status === "granted" && k.key);
 if (!top) return { pending: true, email, customerId, checkoutId };
 return {
 key: top.key,
 email,
 customerId,
 checkoutId,
 orderId: order.id || null,
 licenseKeyId: top.id || null,
 };
}

function fulfillmentKeyForCheckout(checkoutId) {
 return `license-fulfillment/checkout/${checkoutId}.json`;
}
function fulfillmentKeyForLicense(licenseKeyId) {
 return `license-fulfillment/key/${licenseKeyId}.json`;
}

async function readLicenseFulfillment(env, checkoutId) {
 if (!env.SHARES || !checkoutId) return null;
 try {
 const obj = await env.SHARES.get(fulfillmentKeyForCheckout(checkoutId));
 if (!obj) return null;
 return await obj.json();
 } catch {
 return null;
 }
}

async function writeLicenseFulfillment(env, record) {
 if (!env.SHARES || !record?.key) return;
 const payload = {
 ...record,
 updatedAt: new Date().toISOString(),
 };
 const body = JSON.stringify(payload);
 if (record.checkoutId) {
 await env.SHARES.put(fulfillmentKeyForCheckout(record.checkoutId), body, {
 httpMetadata: { contentType: "application/json" },
 });
 }
 if (record.licenseKeyId) {
 await env.SHARES.put(fulfillmentKeyForLicense(record.licenseKeyId), body, {
 httpMetadata: { contentType: "application/json" },
 });
 }
}

async function alreadyEmailedLicense(env, licenseKeyId) {
 if (!env.SHARES || !licenseKeyId) return false;
 try {
 const obj = await env.SHARES.get(fulfillmentKeyForLicense(licenseKeyId));
 if (!obj) return false;
 const data = await obj.json();
 return Boolean(data?.emailedAt);
 } catch {
 return false;
 }
}

async function sendLicenseKeyEmail(env, { email, key, name }) {
 if (!EMAIL_RE.test(String(email || "").trim())) {
 throw new Error("Customer email missing");
 }
 if (!key) throw new Error("License key missing");
 if (!env.ZOHO_CLIENT_ID || !env.ZOHO_CLIENT_SECRET || !env.ZOHO_REFRESH_TOKEN) {
 throw new Error("Zoho mail is not configured");
 }
 const accessToken = await zohoAccessToken(env);
 const accountId = env.ZOHO_ACCOUNT_ID || (await zohoAccountId(accessToken));
 if (!accountId) throw new Error("Could not resolve Zoho account id");

 const from = env.ZOHO_FROM || "noreply@notchpanel.com";
 const to = String(email).trim().toLowerCase();
 const portal = polarPortalUrl(env);
 const greet = name ? `Hi ${name},` : "Hi,";
 const subject = "Your NotchPanel license key";
 const text = [
 greet,
 "",
 "Thanks for buying NotchPanel.",
 "",
 `Your license key: ${key}`,
 "",
 "Open NotchPanel → Activate and paste the key (up to 3 Macs).",
 `Download: https://notchpanel.com/NotchPanel.dmg?v=licensed`,
 `Customer portal: ${portal}`,
 "",
 " - NotchPanel",
 ].join("\n");
 const safeKey = escapeHtml(key);
 const safeName = escapeHtml(name || "");
 const html = `
<!doctype html>
<html><body style="margin:0;padding:24px;background:#f1f1f1;font-family:Helvetica,Arial,sans-serif;color:#161616;">
 <table role="presentation" width="560" cellspacing="0" cellpadding="0" style="max-width:560px;width:100%;margin:0 auto;background:#fff;border-radius:10px;">
 <tr><td style="padding:28px;">
 <p style="margin:0 0 12px;">${safeName ? `Hi ${safeName},` : "Hi,"}</p>
 <p style="margin:0 0 16px;line-height:1.5;">Thanks for buying NotchPanel. Here is your license key:</p>
 <p style="margin:0 0 18px;padding:14px 16px;background:#f7f8fa;border:1px dashed #cfd6e0;border-radius:10px;font-family:Menlo,Monaco,Consolas,monospace;font-size:14px;word-break:break-all;">${safeKey}</p>
 <p style="margin:0 0 12px;line-height:1.5;">Paste it in NotchPanel → Activate (works on up to 3 Macs).</p>
 <p style="margin:0 0 8px;"><a href="https://notchpanel.com/NotchPanel.dmg?v=licensed">Download NotchPanel</a></p>
 <p style="margin:0;"><a href="${escapeHtml(portal)}">Customer portal</a></p>
 <p style="margin:22px 0 0;color:#676767;font-size:13px;"> - NotchPanel</p>
 </td></tr>
 </table>
</body></html>`;
 await zohoSendMail(accessToken, accountId, { from, to, subject, text, html });
}

async function fulfillLicenseDelivery(env, resolved) {
 if (!resolved?.key) return { ok: false, reason: "no_key" };
 const email = resolved.email;
 const licenseKeyId = resolved.licenseKeyId || null;
 if (licenseKeyId && (await alreadyEmailedLicense(env, licenseKeyId))) {
 await writeLicenseFulfillment(env, { ...resolved, emailedAt: "cached" });
 return { ok: true, emailed: false, deduped: true };
 }
 let emailed = false;
 let emailError = null;
 try {
 await sendLicenseKeyEmail(env, {
 email,
 key: resolved.key,
 name: resolved.name || null,
 });
 emailed = true;
 } catch (err) {
 emailError = String(err?.message || err);
 }
 await writeLicenseFulfillment(env, {
 ...resolved,
 emailedAt: emailed ? new Date().toISOString() : null,
 emailError,
 });
 return { ok: true, emailed, emailError };
}

async function verifyPolarWebhookSignature(rawBody, request, secret) {
 const id = request.headers.get("webhook-id") || "";
 const timestamp = request.headers.get("webhook-timestamp") || "";
 const signatureHeader = request.headers.get("webhook-signature") || "";
 if (!id || !timestamp || !signatureHeader || !secret) {
 throw new Error("missing webhook signature headers");
 }
 const ts = Number(timestamp);
 if (!Number.isFinite(ts) || Math.abs(Math.floor(Date.now() / 1000) - ts) > 300) {
 throw new Error("webhook timestamp out of range");
 }
 const signedPayload = `${id}.${timestamp}.${rawBody}`;
 const encoder = new TextEncoder();
 const candidates = [];
 if (secret.startsWith("whsec_")) {
 try {
 candidates.push(fromB64(secret.slice("whsec_".length)));
 } catch {
 /* ignore */
 }
 }
 candidates.push(encoder.encode(secret));

 const offered = signatureHeader
 .split(" ")
 .map((part) => part.trim())
 .filter(Boolean)
 .map((part) => (part.startsWith("v1,") ? part.slice(3) : part));

 for (const keyBytes of candidates) {
 const cryptoKey = await crypto.subtle.importKey(
 "raw",
 keyBytes,
 { name: "HMAC", hash: "SHA-256" },
 false,
 ["sign"],
 );
 const mac = new Uint8Array(await crypto.subtle.sign("HMAC", cryptoKey, encoder.encode(signedPayload)));
 const digest = b64(mac);
 for (const sig of offered) {
 if (timingSafeEqual(digest, sig)) return true;
 }
 }
 throw new Error("invalid webhook signature");
}

const timingSafe = {
 equal(a, b) {
 const aa = String(a);
 const bb = String(b);
 if (aa.length !== bb.length) return false;
 let out = 0;
 for (let i = 0; i < aa.length; i++) out |= aa.charCodeAt(i) ^ bb.charCodeAt(i);
 return out === 0;
 },
};

async function polarWebhook(request, env, ctx) {
 const rawBody = await request.text();
 const secret = env.POLAR_WEBHOOK_SECRET;
 if (!secret) return new Response("webhook not configured", { status: 503 });
 try {
 await verifyPolarWebhookSignature(rawBody, request, secret);
 } catch {
 return new Response("", { status: 403 });
 }

 let event;
 try {
 event = JSON.parse(rawBody);
 } catch {
 return new Response("", { status: 400 });
 }

 const type = event?.type || event?.event || "";
 const data = event?.data || {};

 // Acknowledge quickly; fulfill in background so Polar doesn't time out.
 ctx.waitUntil(
 (async () => {
 try {
 let resolved = null;
 if (type === "benefit_grant.created" || type === "benefit_grant.updated") {
 resolved = await resolveLicenseFromGrant(env, data);
 } else if (type === "order.paid") {
 resolved = await resolveLicenseFromOrder(env, data);
 } else {
 return;
 }
 if (!resolved || resolved.skip || resolved.pending || !resolved.key) return;
 // Attach checkout id from order when present for the activate page cache.
 if (!resolved.checkoutId && data?.checkout_id) resolved.checkoutId = data.checkout_id;
 if (!resolved.name) {
 resolved.name = data?.customer?.name || data?.billing_name || null;
 }
 await fulfillLicenseDelivery(env, resolved);
 } catch (err) {
 console.error("polar webhook fulfill failed", String(err?.message || err));
 }
 })(),
 );

 return new Response("", { status: 202 });
}

async function enterpriseInquiry(request, env) {
 const body = await request.json().catch(() => null);
 if (!body || typeof body !== "object") {
 return json({ error: "Invalid JSON body" }, 400);
 }

 const email = String(body.email || "")
 .trim()
 .toLowerCase();
 const name = String(body.name || "").trim().slice(0, 120);
 const company = String(body.company || "").trim().slice(0, 160);
 const seats = String(body.seats || "").trim();
 const message = String(body.message || "").trim().slice(0, 4000);

 if (!EMAIL_RE.test(email)) return json({ error: "Valid work email required" }, 400);
 if (!name) return json({ error: "Name required" }, 400);
 if (!company) return json({ error: "Company required" }, 400);
 if (!ENTERPRISE_SEATS.has(seats)) return json({ error: "Select a seat range" }, 400);
 if (message.length < 8) return json({ error: "Please add a short message" }, 400);

 if (!env.ZOHO_CLIENT_ID || !env.ZOHO_CLIENT_SECRET || !env.ZOHO_REFRESH_TOKEN) {
 return json({ error: "Email is not configured. Please write to sales@notchpanel.com." }, 503);
 }

 let accessToken;
 let accountId;
 try {
 accessToken = await zohoAccessToken(env);
 accountId = env.ZOHO_ACCOUNT_ID || (await zohoAccountId(accessToken));
 if (!accountId) throw new Error("Could not resolve Zoho account id");
 } catch (err) {
 return json({ error: `Mail auth failed: ${String(err?.message || err)}` }, 502);
 }

 const from = env.ZOHO_FROM || "noreply@notchpanel.com";
 const salesTo = env.ENTERPRISE_TO || "sales@notchpanel.com";
 const safeName = escapeHtml(name);
 const safeEmail = escapeHtml(email);
 const safeCompany = escapeHtml(company);
 const safeSeats = escapeHtml(seats);
 const safeMessage = escapeHtml(message).replace(/\n/g, "<br/>");
 const subject = `Enterprise inquiry - ${company}`;
 const textBody = [
 `New enterprise inquiry from notchpanel.com/enterprise`,
 ``,
 `Name: ${name}`,
 `Email: ${email}`,
 `Company: ${company}`,
 `Seats: ${seats}`,
 ``,
 message,
 ].join("\n");
 const html = `
<!doctype html>
<html><body style="margin:0;padding:24px;background:#f1f1f1;font-family:Helvetica,Arial,sans-serif;color:#161616;">
 <table role="presentation" width="560" cellspacing="0" cellpadding="0" style="max-width:560px;width:100%;margin:0 auto;background:#fff;border-radius:10px;">
 <tr><td style="padding:28px 28px 8px;">
 <p style="margin:0 0 6px;font-size:12px;letter-spacing:0.06em;text-transform:uppercase;color:#676767;">Enterprise</p>
 <h1 style="margin:0 0 18px;font-size:22px;">New inquiry from ${safeCompany}</h1>
 <p style="margin:0 0 8px;"><strong>Name:</strong> ${safeName}</p>
 <p style="margin:0 0 8px;"><strong>Email:</strong> <a href="mailto:${safeEmail}">${safeEmail}</a></p>
 <p style="margin:0 0 8px;"><strong>Company:</strong> ${safeCompany}</p>
 <p style="margin:0 0 18px;"><strong>Seats:</strong> ${safeSeats}</p>
 <p style="margin:0 0 8px;"><strong>Message</strong></p>
 <p style="margin:0;line-height:1.5;color:#333;">${safeMessage}</p>
 </td></tr>
 <tr><td style="padding:18px 28px 28px;font-size:12px;color:#676767;">Sent from https://notchpanel.com/enterprise</td></tr>
 </table>
</body></html>`;

 // Zoho only allows verified Reply-To addresses - put the lead email in the body instead.
 try {
 await zohoSendMail(accessToken, accountId, {
 from,
 to: salesTo,
 subject,
 text: textBody,
 html,
 });
 } catch (err) {
 return json({ error: `Could not send: ${String(err?.message || err)}` }, 502);
 }

 // Best-effort confirmation to the submitter (do not fail the request if this bounces).
 try {
 const confirmSubject = `We got your NotchPanel enterprise request`;
 const confirmText = [
 `Hi ${name},`,
 ``,
 `Thanks for reaching out about NotchPanel for ${company}.`,
 `We received your note and will reply from sales@notchpanel.com.`,
 ``,
 ` - NotchPanel`,
 ].join("\n");
 const confirmHtml = `
<!doctype html>
<html><body style="margin:0;padding:24px;background:#f1f1f1;font-family:Helvetica,Arial,sans-serif;color:#161616;">
 <table role="presentation" width="560" style="max-width:560px;width:100%;margin:0 auto;background:#fff;border-radius:10px;">
 <tr><td style="padding:28px;">
 <p style="margin:0 0 12px;">Hi ${safeName},</p>
 <p style="margin:0 0 12px;line-height:1.5;">Thanks for reaching out about NotchPanel for <strong>${safeCompany}</strong>. We received your note and will reply from <a href="mailto:sales@notchpanel.com">sales@notchpanel.com</a>.</p>
 <p style="margin:18px 0 0;color:#676767;font-size:13px;"> - NotchPanel</p>
 </td></tr>
 </table>
</body></html>`;
 await zohoSendMail(accessToken, accountId, {
 from,
 to: email,
 subject: confirmSubject,
 text: confirmText,
 html: confirmHtml,
 });
 } catch {
 /* ignore confirmation failures */
 }

 return json({ ok: true });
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
