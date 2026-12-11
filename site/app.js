const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

async function loadOffer() {
  const offer = { price: "$29", checkoutURL: "", downloadURL: "/macsound/MacSound.zip?v=trial" };
  try {
    const response = await fetch("checkout.json", { cache: "no-store" });
    if (response.ok) Object.assign(offer, await response.json());
  } catch {
    /* the page still offers the download */
  }

  document.querySelectorAll("[data-price]").forEach((node) => {
    node.textContent = offer.price;
  });

  document.querySelectorAll("[data-download]").forEach((node) => {
    node.href = offer.downloadURL;
  });

  const purchase = document.querySelector("#purchase");
  const url = (offer.checkoutURL || "").trim();
  if (purchase && url.startsWith("https://")) {
    purchase.href = url;
    purchase.textContent = `Buy for ${offer.price}`;
    purchase.hidden = false;
  }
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
    { rootMargin: "-40% 0px -50% 0px", threshold: 0 }
  );
  sections.forEach((section) => observer.observe(section));
}

loadOffer();
markNav();

if (!reduced) {
  document.querySelector(".hero-copy")?.animate(
    [
      { opacity: 0, transform: "translateY(12px)" },
      { opacity: 1, transform: "none" }
    ],
    { duration: 700, easing: "cubic-bezier(.2,.7,.2,1)", fill: "both" }
  );
}
