async function loadOffer() {
  const offer = {
    price: "$9",
    compareAt: "$18",
    saleLabel: "End of year sale",
    saleEnds: "2027-01-13T18:29:59.000Z",
    checkoutURL: "",
    downloadURL: "/notchpanel/NotchPanel.zip?v=trial",
  };
  try {
    const response = await fetch("checkout.json", { cache: "no-store" });
    if (response.ok) Object.assign(offer, await response.json());
  } catch {
    /* the page still offers the download and the price written in the HTML */
  }

  const endsAt = Date.parse(offer.saleEnds || "");
  const onSale = Number.isFinite(endsAt) && endsAt > Date.now();
  const payPrice = offer.price;

  document.querySelectorAll("[data-price]").forEach((node) => {
    node.textContent = payPrice;
  });

  const saleBlocks = [...document.querySelectorAll("#sale, #hero-sale, #countdown")];
  const compares = [...document.querySelectorAll("[data-compare-at]")];
  const saleLabels = [...document.querySelectorAll("[data-sale-label]")];
  const clocks = [...document.querySelectorAll("[data-countdown]")];

  saleLabels.forEach((node) => {
    if (offer.saleLabel) node.textContent = offer.saleLabel;
  });
  compares.forEach((node) => {
    node.hidden = !(onSale && offer.compareAt);
    if (offer.compareAt) node.textContent = offer.compareAt;
  });
  saleBlocks.forEach((node) => {
    node.hidden = !onSale;
  });

  if (onSale && clocks.length) {
    const endSale = () => {
      saleBlocks.forEach((node) => {
        node.hidden = true;
      });
      compares.forEach((node) => {
        node.hidden = true;
      });
    };
    startCountdown(clocks, endsAt, endSale);
  }

  const url = (offer.checkoutURL || "").trim();
  if (url.startsWith("https://")) {
    document.querySelectorAll("[data-purchase]").forEach((node) => {
      node.href = url;
      if (node.hasAttribute("data-purchase-label")) {
        node.textContent = `Buy for ${payPrice}`;
      }
    });
  }
}

function startCountdown(nodes, endsAt, onEnd) {
  const clocks = Array.isArray(nodes) ? nodes.filter(Boolean) : [nodes].filter(Boolean);
  if (!clocks.length) return;
  const tick = () => {
    const left = endsAt - Date.now();
    const pad = (n) => String(n).padStart(2, "0");
    if (left <= 0) {
      clocks.forEach((node) => {
        node.textContent = "0d 00:00:00";
      });
      onEnd?.();
      return;
    }
    const total = Math.floor(left / 1000);
    const days = Math.floor(total / 86400);
    const hours = Math.floor((total % 86400) / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    const text = `${days}d ${pad(hours)}:${pad(minutes)}:${pad(seconds)}`;
    clocks.forEach((node) => {
      node.textContent = text;
    });
    window.setTimeout(tick, 1000);
  };
  tick();
}

function markNav() {
  const links = [...document.querySelectorAll("nav a[href^='#']")];
  const sections = links
    .map((link) => document.querySelector(link.getAttribute("href")))
    .filter(Boolean);
  if (!sections.length) return;

  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        links.forEach((link) => {
          link.classList.toggle("is-on", link.getAttribute("href") === `#${entry.target.id}`);
        });
      });
    },
    { rootMargin: "-45% 0px -45% 0px", threshold: 0 }
  );
  sections.forEach((section) => observer.observe(section));
}

function installDialog() {
  const dialog = document.querySelector("#install");
  if (!dialog) return;
  document.querySelectorAll("[data-download]").forEach((node) => {
    node.addEventListener("click", () => {
      if (typeof dialog.showModal === "function") dialog.showModal();
    });
  });
  document.querySelectorAll("[data-copy]").forEach((button) => {
    button.addEventListener("click", async () => {
      const command = button.getAttribute("data-copy") || "";
      const label = button.getAttribute("aria-label") || "Copy";
      try {
        await navigator.clipboard.writeText(command);
        button.classList.add("is-copied");
        button.setAttribute("aria-label", "Copied");
        setTimeout(() => {
          button.classList.remove("is-copied");
          button.setAttribute("aria-label", label);
        }, 1200);
      } catch {
        button.setAttribute("aria-label", "Copy failed");
      }
    });
  });
  if (location.hash === "#install") dialog.showModal();
}

function mobileMenu() {
  const button = document.querySelector("[data-menu]");
  const panel = document.querySelector("#hdr-mobile");
  if (!button || !panel) return;
  const close = () => {
    button.setAttribute("aria-expanded", "false");
    panel.classList.remove("is-open");
  };
  button.addEventListener("click", () => {
    const open = button.getAttribute("aria-expanded") === "true";
    button.setAttribute("aria-expanded", String(!open));
    panel.classList.toggle("is-open", !open);
  });
  panel.querySelectorAll("a").forEach((link) => link.addEventListener("click", close));
}

function heroReviews() {
  const deck = document.querySelector("#hero-cards");
  if (!deck) return;
  const slots = ["a", "b", "c", "d", "e", "f"];
  document.querySelectorAll("[data-review]").forEach((review, index) => {
    if (index >= slots.length) return;
    const name = review.querySelector("[data-review-name]")?.textContent?.trim() || "";
    const text = review.querySelector("[data-review-text]")?.textContent?.trim() || "";
    const card = document.createElement("div");
    card.className = `sc__card sc__card--${slots[index]}`;
    const votes = document.createElement("div");
    votes.className = "sc__votes";
    const star = document.createElement("span");
    star.textContent = "★";
    votes.append(star, "5");
    const body = document.createElement("div");
    body.className = "sc__body";
    const sub = document.createElement("span");
    sub.className = "sc__sub";
    sub.textContent = name;
    const title = document.createElement("span");
    title.className = "sc__t";
    title.textContent = text;
    body.append(sub, title);
    card.append(votes, body);
    deck.append(card);
  });
}

loadOffer();
markNav();
installDialog();
mobileMenu();
heroReviews();
