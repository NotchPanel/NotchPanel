import { GlowPricing, type GlowPlan } from "@/components/ui/glow-pricing";

const POLAR_CHECKOUT =
 "https://buy.polar.sh/polar_cl_wA4HPvbp23HP83EzhjWAZaiet5o5WvTCyLLWj2Q6LnB";

function openInstallDialog() {
 const dialog = document.getElementById("install");
 if (dialog && "showModal" in dialog) {
 (dialog as HTMLDialogElement).showModal();
 return;
 }
 window.location.hash = "install";
}

const PLANS: GlowPlan[] = [
 {
 id: "free",
 audience: "For individuals",
 name: "Personal",
 description: "Install free and share password-gated files from the Mac notch.",
 monthlyPrice: "Free",
 yearlyPrice: "Free",
 monthlyNote: "10 MB worldwide Share",
 yearlyNote: "10 MB worldwide Share",
 ctaLabel: "Install free",
 ctaOnClick: openInstallDialog,
 finePrint: "Homebrew, npm, GitHub, or DMG",
 features: [
 "brew install --cask notchpanel",
 "Max file size 10 MB (pool is the cap)",
 "Password-gated download links",
 "Mixer, clipboard, Companion - 30-day trial",
 "Upgrade anytime with a Polar key",
 ],
 },
 {
 id: "license",
 audience: "Most chosen",
 name: "License",
 description: "One Polar key unlocks 2 GB Share and the full mixer on up to three Macs.",
 monthlyPrice: "$9",
 yearlyPrice: "$9",
 monthlyNote: "One-time via Polar",
 yearlyNote: "One-time via Polar",
 ctaLabel: "Buy for $9",
 ctaHref: POLAR_CHECKOUT,
 finePrint: "Paste the key in Help → Activation",
 featured: true,
 badge: "Most popular",
 features: [
 "Everything in Personal",
 "2 GB active worldwide Share",
 "No separate upload cap beyond remaining pool",
 "One key, up to three Macs",
 "Mixer unlocked after the trial",
 "Buy once - no subscription",
 ],
 },
 {
 id: "enterprise",
 audience: "For companies",
 name: "Enterprise",
 description: "Volume seats, larger Share pools, and rollout help for teams and fleets.",
 monthlyPrice: "Custom",
 yearlyPrice: "Custom",
 monthlyNote: "Volume seats and Share pools",
 yearlyNote: "Volume seats and Share pools",
 ctaLabel: "Talk to sales",
 ctaHref: "/enterprise",
 finePrint: "We reply from sales@notchpanel.com",
 features: [
 "Everything in License",
 "More than three Macs per org",
 "Larger worldwide Share pools",
 "IT / rollout help",
 "Invoice / PO when needed",
 "Dedicated sales contact",
 ],
 },
];

export function NotchPanelGlowPricing() {
 return (
 <GlowPricing
 eyebrow="Pricing"
 titleLine1="Simple pricing that"
 titleLine2="grows with you."
 lead="Start free with 10 MB Share. Unlock 2 GB with one $9 license - or talk to us for fleets."
 saveText="Buy once · Polar"
 showBillingToggle={false}
 plans={PLANS}
 finePrint="Apple silicon. macOS 14.4 or later. On a display without a notch, NotchPanel uses the menu bar. LAN Share on Wi‑Fi is separate and not counted against the cloud pool."
 />
 );
}
