import { SkylineFreelanceHero } from "@/components/ui/skyline-freelance-hero";

const NAV = [
 { label: "Share", href: "#share" },
 { label: "Plans", href: "#plans" },
 { label: "Help", href: "/help" },
 { label: "License", href: "#pricing" },
 { label: "Enterprise", href: "/enterprise" },
];

const PARTNERS = [
 { name: "Homebrew", style: "bold" as const },
 { name: "npm", style: "caps" as const },
 { name: "Polar", style: "mono" as const },
 { name: "Cloudflare", style: "serif" as const },
 { name: "GitHub", style: "italic" as const },
 { name: "macOS", style: "geometric" as const },
];

function openInstallDialog() {
 const dialog = document.getElementById("install");
 if (dialog && "showModal" in dialog) {
 (dialog as HTMLDialogElement).showModal();
 return;
 }
 window.location.hash = "hero";
}

export function NotchPanelSkylineHero() {
 return (
 <SkylineFreelanceHero
 brandName="NotchPanel"
 brandLogoUrl="/media/new-logo-with-text.png?v=1"
 headlineLine1="Worldwide Share"
 headlineLine2="from the Mac notch"
 subheadline="10 MB free cloud storage to send a password link anywhere. Expand to 2 GB with one $9 license - plus mixer and Companion in the same shelf."
 primaryCtaLabel="Install free"
 secondaryCtaLabel="See product"
 navItems={NAV}
 dashboardVideoUrl="/media/product-demo.mp4?v=8"
 dashboardVideoPoster="/media/product-demo-poster.jpg?v=8"
 dashboardImageAlt="NotchPanel product demo"
 skyImageUrl="https://images.unsplash.com/photo-1504608524841-42fd20b3c9f1?auto=format&fit=crop&w=2400&q=80"
 trustedByText="Install free with Homebrew, npm, GitHub, or DMG - activate with Polar when you need 2 GB"
 partners={PARTNERS}
 tiltAngle={18}
 theme="light"
 onPrimaryCtaClick={openInstallDialog}
 onSecondaryCtaClick={() => {
 document.getElementById("plans")?.scrollIntoView({ behavior: "smooth" });
 }}
 onTrialSubmit={() => {
 openInstallDialog();
 }}
 />
 );
}
