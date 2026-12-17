/**
 * Consent Mode + Google Analytics 4 (gtag) for notchpanel.com.
 * Always loads the Measurement ID so GA can detect the tag.
 * analytics_storage stays denied until cookie consent includes analytics
 * (see cookie-consent.js).
 */
(function () {
  const CONFIG_URL = "/analytics.json";
  let measurementId = "";
  let loaded = false;

  function hasAnalyticsConsent() {
    try {
      const raw = localStorage.getItem("gdpr_cookie_consent");
      if (!raw) return false;
      const data = JSON.parse(raw);
      if (!data || data.policyVersion !== "1") return false;
      if (data.expiresAt && Date.now() > Number(data.expiresAt)) return false;
      return Boolean(data.categories && data.categories.analytics);
    } catch {
      return false;
    }
  }

  function gtag() {
    window.dataLayer.push(arguments);
  }

  function ensureGtag(id) {
    if (loaded || !id || !/^G-[A-Z0-9]+$/i.test(id)) return;
    loaded = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = gtag;

    gtag("consent", "default", {
      analytics_storage: "denied",
      ad_storage: "denied",
      ad_user_data: "denied",
      ad_personalization: "denied",
      wait_for_update: 500,
    });

    gtag("js", new Date());
    gtag("config", id, {
      anonymize_ip: true,
      allow_google_signals: false,
      allow_ad_personalization_signals: false,
    });

    const s = document.createElement("script");
    s.async = true;
    s.src =
      "https://www.googletagmanager.com/gtag/js?id=" + encodeURIComponent(id);
    document.head.appendChild(s);
  }

  function applyConsent(granted) {
    if (!window.gtag) return;
    window.gtag("consent", "update", {
      analytics_storage: granted ? "granted" : "denied",
      ad_storage: "denied",
      ad_user_data: "denied",
      ad_personalization: "denied",
    });
  }

  function syncConsent() {
    if (!measurementId) return;
    ensureGtag(measurementId);
    applyConsent(hasAnalyticsConsent());
  }

  fetch(CONFIG_URL, { credentials: "same-origin" })
    .then((r) => (r.ok ? r.json() : null))
    .then((cfg) => {
      measurementId = String((cfg && cfg.measurementId) || "").trim();
      syncConsent();
    })
    .catch(() => {});

  window.addEventListener("np:cookie-consent", (ev) => {
    const cats = ev.detail && ev.detail.categories;
    if (!measurementId) return;
    ensureGtag(measurementId);
    applyConsent(Boolean(cats && cats.analytics));
  });

  window.npAnalytics = {
    getMeasurementId: () => measurementId,
    refresh: syncConsent,
  };
})();
