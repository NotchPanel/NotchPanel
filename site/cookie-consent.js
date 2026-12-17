/**
 * CookieConsentBanner - NotchPanel port of Framer CookieConsentBanner-gofM
 * Glass floating box + preferences modal. Persists to localStorage.
 */
(function () {
 const CONSENT_KEY = "gdpr_cookie_consent";
 const POLICY_VERSION = "1";
 const EXPIRY_DAYS = 365;

 const COPY = {
 title: "Cookie Settings",
 description:
 "We use cookies to improve your experience, analyze traffic, and provide personalized content.",
 accept: "Accept",
 acceptNecessary: "Only necessary",
 reject: "Reject",
 customize: "Customize",
 save: "Save preferences",
 settingsButton: "Cookies",
 openSettings: "Open settings",
 privacy: "Privacy",
 cookie: "Cookie Policy",
 modalLead: "Choose which optional cookies you want to allow.",
 categories: {
 necessary: {
 name: "Necessary",
 desc: "Enables basic functions and security.",
 },
 functional: {
 name: "Functional",
 desc: "Enables videos, maps and personalized content.",
 },
 analytics: {
 name: "Analytics",
 desc: "Helps us understand how the website is used.",
 },
 marketing: {
 name: "Marketing",
 desc: "Enables personalized advertising and tracking.",
 },
 },
 };

 const LINKS = {
 privacy: "/legal/privacy",
 cookie: "/legal/privacy-choices",
 };

 const DEFAULTS = {
 necessary: true,
 functional: false,
 analytics: false,
 marketing: false,
 };

 function readConsent() {
 try {
 const raw = localStorage.getItem(CONSENT_KEY);
 if (!raw) return null;
 const data = JSON.parse(raw);
 if (!data || typeof data !== "object") return null;
 if (data.policyVersion !== POLICY_VERSION) return null;
 if (data.expiresAt && Date.now() > Number(data.expiresAt)) return null;
 return data;
 } catch {
 return null;
 }
 }

 function writeConsent(categories) {
 const payload = {
 policyVersion: POLICY_VERSION,
 decidedAt: Date.now(),
 expiresAt: Date.now() + EXPIRY_DAYS * 86400000,
 categories: {
 necessary: true,
 functional: Boolean(categories.functional),
 analytics: Boolean(categories.analytics),
 marketing: Boolean(categories.marketing),
 },
 };
 localStorage.setItem(CONSENT_KEY, JSON.stringify(payload));
 window.dispatchEvent(
 new CustomEvent("np:cookie-consent", { detail: payload })
 );
 return payload;
 }

 function clearConsent() {
 localStorage.removeItem(CONSENT_KEY);
 }

 function el(tag, attrs, children) {
 const node = document.createElement(tag);
 if (attrs) {
 Object.entries(attrs).forEach(([k, v]) => {
 if (v == null || v === false) return;
 if (k === "className") node.className = v;
 else if (k === "text") node.textContent = v;
 else if (k === "html") node.innerHTML = v;
 else if (k.startsWith("on") && typeof v === "function") {
 node.addEventListener(k.slice(2).toLowerCase(), v);
 } else node.setAttribute(k, v === true ? "" : String(v));
 });
 }
 (children || []).forEach((c) => {
 if (c == null) return;
 node.appendChild(typeof c === "string" ? document.createTextNode(c) : c);
 });
 return node;
 }

 function injectStyles() {
 if (document.getElementById("np-cookie-styles")) return;
 const css = `
#np-cookie-root{all:initial;font-family:Inter,ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif}
#np-cookie-root *{box-sizing:border-box}
.np-cc-fab{
 position:fixed;z-index:2147483000;left:16px;bottom:16px;
 display:inline-flex;align-items:center;gap:8px;
 padding:10px 14px;border:0;border-radius:999px;cursor:pointer;
 background:rgba(41,49,54,.95);color:#fff;font:600 13px/1 Inter,system-ui,sans-serif;
 box-shadow:0 8px 24px rgba(0,0,0,.25);backdrop-filter:blur(20px);-webkit-backdrop-filter:blur(20px);
}
.np-cc-fab:hover{background:rgba(29,35,39,.98)}
.np-cc-fab svg{width:14px;height:14px}
.np-cc-banner{
 position:fixed;z-index:2147483001;left:16px;bottom:16px;width:min(380px,calc(100vw - 32px));
 padding:20px;border-radius:20px;color:#fff;
 background:rgba(41,49,54,.95);backdrop-filter:blur(20px);-webkit-backdrop-filter:blur(20px);
 box-shadow:0 24px 48px rgba(0,0,0,.35),0 0 0 1px rgba(255,255,255,.08);
}
.np-cc-banner h2{margin:0 0 8px;font:700 18px/1.2 Inter,system-ui,sans-serif;letter-spacing:-.02em}
.np-cc-banner p{margin:0;font:400 13px/1.45 Inter,system-ui,sans-serif;color:rgba(255,255,255,.72)}
.np-cc-links{display:flex;flex-wrap:wrap;gap:12px;margin-top:12px}
.np-cc-links a{color:#fff;font:600 12px/1 Inter,system-ui,sans-serif;text-decoration:underline;text-underline-offset:2px;opacity:.85}
.np-cc-links a:hover{opacity:1}
.np-cc-actions{display:flex;flex-direction:column;gap:8px;margin-top:16px}
.np-cc-btn{
 display:inline-flex;align-items:center;justify-content:center;gap:8px;width:100%;
 min-height:42px;border-radius:999px;border:0;cursor:pointer;
 font:600 13px/1 Inter,system-ui,sans-serif;transition:transform .15s ease,opacity .15s ease;
}
.np-cc-btn:hover{transform:translateY(-1px)}
.np-cc-btn--primary{background:#fff;color:#0f110e}
.np-cc-btn--ghost{background:rgba(255,255,255,.12);color:#fff}
.np-cc-btn--ghost:hover{background:rgba(255,255,255,.18)}
.np-cc-btn--link{background:transparent;color:rgba(255,255,255,.8);min-height:auto;padding:6px;text-decoration:underline;text-underline-offset:2px}
.np-cc-overlay{
 position:fixed;inset:0;z-index:2147483002;display:flex;align-items:center;justify-content:center;
 padding:20px;background:rgba(0,0,0,.45);backdrop-filter:blur(8px);-webkit-backdrop-filter:blur(8px);
}
.np-cc-modal{
 width:min(440px,100%);max-height:min(88vh,640px);overflow:auto;
 background:#fff;color:#0f110e;border-radius:22px;padding:22px;
 box-shadow:0 24px 48px rgba(0,0,0,.3);
}
.np-cc-modal__head{display:flex;align-items:flex-start;justify-content:space-between;gap:12px;margin-bottom:8px}
.np-cc-modal__head h2{margin:0;font:700 22px/1.15 Inter,system-ui,sans-serif;letter-spacing:-.03em}
.np-cc-close{
 border:0;background:transparent;color:#6b7166;cursor:pointer;width:32px;height:32px;border-radius:999px;
 display:inline-flex;align-items:center;justify-content:center;font-size:20px;line-height:1;
}
.np-cc-close:hover{background:#f2f2ee;color:#0f110e}
.np-cc-modal p.lead{margin:0 0 16px;font:400 14px/1.45 Inter,system-ui,sans-serif;color:#5c6356}
.np-cc-cats{display:flex;flex-direction:column;gap:10px}
.np-cc-cat{
 display:flex;align-items:center;justify-content:space-between;gap:14px;
 padding:12px 14px;border-radius:14px;background:#f4f5f0;border:1px solid #e4e6dc;
}
.np-cc-cat h3{margin:0;font:600 14px/1.2 Inter,system-ui,sans-serif}
.np-cc-cat p{margin:4px 0 0;font:400 12px/1.4 Inter,system-ui,sans-serif;color:#6b7166}
.np-cc-toggle{
 position:relative;width:44px;height:26px;border-radius:999px;border:0;cursor:pointer;flex-shrink:0;
 background:#cecfc7;transition:background .2s ease;
}
.np-cc-toggle[aria-checked="true"]{background:#2563c6}
.np-cc-toggle[disabled]{opacity:.55;cursor:not-allowed}
.np-cc-toggle i{
 position:absolute;top:3px;left:3px;width:20px;height:20px;border-radius:50%;background:#fff;
 box-shadow:0 2px 4px rgba(0,0,0,.2);transition:transform .2s ease;pointer-events:none;
}
.np-cc-toggle[aria-checked="true"] i{transform:translateX(18px)}
.np-cc-modal__foot{margin-top:18px;display:flex;flex-direction:column;gap:10px}
.np-cc-fine{margin:0;font:400 11px/1.4 Inter,system-ui,sans-serif;color:#8b93a3}
.np-cc-modal__btns{display:flex;flex-wrap:wrap;gap:8px}
.np-cc-modal__btns .np-cc-btn{width:auto;flex:1;min-width:140px;padding:0 16px}
.np-cc-btn--dark{background:#0f110e;color:#fff}
.np-cc-btn--outline{background:#fff;color:#0f110e;border:1px solid #cecfc7}
@media (max-width:480px){
 .np-cc-banner,.np-cc-fab{left:12px;right:12px;width:auto;bottom:12px}
}
@media (prefers-reduced-motion:reduce){
 .np-cc-btn,.np-cc-toggle i{transition:none}
}
`;
 document.head.appendChild(el("style", { id: "np-cookie-styles", text: css }));
 }

 function cookieIcon() {
 const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
 svg.setAttribute("viewBox", "0 0 24 24");
 svg.setAttribute("fill", "none");
 svg.setAttribute("stroke", "currentColor");
 svg.setAttribute("stroke-width", "2");
 svg.setAttribute("aria-hidden", "true");
 svg.innerHTML =
 '<path d="M12 2a10 10 0 1 0 10 10 4 4 0 0 1-5-5 4 4 0 0 1-5-5Z"/><circle cx="8.5" cy="10.5" r="1" fill="currentColor" stroke="none"/><circle cx="12.5" cy="15.5" r="1" fill="currentColor" stroke="none"/><circle cx="16" cy="11" r="1" fill="currentColor" stroke="none"/>';
 return svg;
 }

 let root;
 let draft = { ...DEFAULTS };
 let bannerOpen = false;
 let modalOpen = false;

 function destroyUI() {
 if (root) root.replaceChildren();
 bannerOpen = false;
 modalOpen = false;
 }

 function showFab() {
 destroyUI();
 const fab = el(
 "button",
 {
 type: "button",
 className: "np-cc-fab",
 "aria-label": COPY.openSettings,
 onClick: () => openBanner(true),
 },
 [cookieIcon(), document.createTextNode(COPY.settingsButton)]
 );
 root.appendChild(fab);
 }

 function openBanner(fromFab) {
 destroyUI();
 bannerOpen = true;
 const existing = readConsent();
 if (existing && existing.categories) {
 draft = { ...DEFAULTS, ...existing.categories, necessary: true };
 } else {
 draft = { ...DEFAULTS };
 }

 const banner = el("aside", {
 className: "np-cc-banner",
 role: "dialog",
 "aria-modal": "false",
 "aria-labelledby": "np-cc-title",
 });

 banner.appendChild(el("h2", { id: "np-cc-title", text: COPY.title }));
 banner.appendChild(el("p", { text: COPY.description }));

 const links = el("div", { className: "np-cc-links" }, [
 el("a", { href: LINKS.privacy, text: COPY.privacy }),
 el("a", { href: LINKS.cookie, text: COPY.cookie }),
 ]);
 banner.appendChild(links);

 const actions = el("div", { className: "np-cc-actions" }, [
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--primary",
 onClick: () => {
 writeConsent({
 necessary: true,
 functional: true,
 analytics: true,
 marketing: true,
 });
 showFab();
 },
 },
 [COPY.accept]
 ),
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--ghost",
 onClick: () => {
 writeConsent({ ...DEFAULTS });
 showFab();
 },
 },
 [COPY.acceptNecessary]
 ),
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--link",
 onClick: openModal,
 },
 [COPY.customize]
 ),
 ]);

 if (fromFab || existing) {
 actions.appendChild(
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--link",
 onClick: () => {
 writeConsent({ ...DEFAULTS });
 showFab();
 },
 },
 [COPY.reject]
 )
 );
 }

 banner.appendChild(actions);
 root.appendChild(banner);
 }

 function toggleRow(key, locked) {
 const cat = COPY.categories[key];
 const active = Boolean(draft[key]);
 const btn = el(
 "button",
 {
 type: "button",
 className: "np-cc-toggle",
 role: "switch",
 "aria-checked": active ? "true" : "false",
 "aria-label": cat.name,
 disabled: locked || undefined,
 onClick: locked
 ? undefined
 : () => {
 draft[key] = !draft[key];
 openModal();
 },
 },
 [el("i")]
 );
 return el("div", { className: "np-cc-cat" }, [
 el("div", null, [
 el("h3", { text: cat.name }),
 el("p", { text: cat.desc }),
 ]),
 btn,
 ]);
 }

 function openModal() {
 modalOpen = true;
 const overlay = root.querySelector(".np-cc-overlay");
 if (overlay) overlay.remove();

 const dialog = el("div", {
 className: "np-cc-overlay",
 role: "presentation",
 onClick: (e) => {
 if (e.target === dialog) closeModal();
 },
 });

 const modal = el("div", {
 className: "np-cc-modal",
 role: "dialog",
 "aria-modal": "true",
 "aria-labelledby": "np-cc-modal-title",
 });

 const head = el("div", { className: "np-cc-modal__head" }, [
 el("h2", { id: "np-cc-modal-title", text: COPY.title }),
 el(
 "button",
 {
 type: "button",
 className: "np-cc-close",
 "aria-label": "Close",
 onClick: closeModal,
 },
 ["×"]
 ),
 ]);

 modal.appendChild(head);
 modal.appendChild(el("p", { className: "lead", text: COPY.modalLead }));
 modal.appendChild(
 el("div", { className: "np-cc-cats" }, [
 toggleRow("necessary", true),
 toggleRow("functional", false),
 toggleRow("analytics", false),
 toggleRow("marketing", false),
 ])
 );

 const foot = el("div", { className: "np-cc-modal__foot" }, [
 el("p", {
 className: "np-cc-fine",
 text: `Your choices are saved for ${EXPIRY_DAYS} days or until policy version ${POLICY_VERSION} changes.`,
 }),
 el("div", { className: "np-cc-modal__btns" }, [
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--outline",
 onClick: () => {
 clearConsent();
 draft = { ...DEFAULTS };
 openModal();
 },
 },
 ["Reset choices"]
 ),
 el(
 "button",
 {
 type: "button",
 className: "np-cc-btn np-cc-btn--dark",
 onClick: () => {
 writeConsent(draft);
 showFab();
 },
 },
 [COPY.save]
 ),
 ]),
 ]);
 modal.appendChild(foot);
 dialog.appendChild(modal);
 root.appendChild(dialog);

 const onKey = (e) => {
 if (e.key === "Escape") {
 closeModal();
 document.removeEventListener("keydown", onKey);
 }
 };
 document.addEventListener("keydown", onKey);
 }

 function closeModal() {
 const overlay = root && root.querySelector(".np-cc-overlay");
 if (overlay) overlay.remove();
 modalOpen = false;
 if (!bannerOpen && !readConsent()) openBanner(false);
 else if (!bannerOpen) showFab();
 }

 function boot() {
 injectStyles();
 root = document.getElementById("np-cookie-consent");
 if (!root) {
 root = el("div", { id: "np-cookie-consent" });
 document.body.appendChild(root);
 }
 root.setAttribute("data-np-cookie", "1");

 const existing = readConsent();
 if (existing) {
 window.dispatchEvent(
 new CustomEvent("np:cookie-consent", { detail: existing })
 );
 showFab();
 } else {
 openBanner(false);
 }

 window.npCookieConsent = {
 open: () => openBanner(true),
 openSettings: openModal,
 get: readConsent,
 reset: () => {
 clearConsent();
 openBanner(false);
 },
 };
 }

 if (document.readyState === "loading") {
 document.addEventListener("DOMContentLoaded", boot);
 } else {
 boot();
 }
})();
