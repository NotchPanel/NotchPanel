import { AppleCarousel, type AppleCarouselSlide } from "@/components/ui/apple-carousel";

function openInstallDialog() {
 const dialog = document.getElementById("install");
 if (dialog && "showModal" in dialog) {
 (dialog as HTMLDialogElement).showModal();
 return;
 }
 window.location.hash = "install";
}

const SLIDES: AppleCarouselSlide[] = [
 {
 image: "/media/features/hero-share.jpg?v=1",
 alt: "Earth at night - worldwide connectivity",
 title: "Worldwide Share",
 subtitle: "Password links from the Mac notch.",
 primaryLabel: "See plans",
 primaryHref: "#plans",
 secondaryLabel: "Install free",
 secondaryOnClick: openInstallDialog,
 accentColor: "#2563c6",
 },
 {
 image: "/media/features/hero-mac.jpg?v=1",
 alt: "MacBook glowing in the dark",
 title: "From the notch",
 subtitle: "Share, mixer, and Companion in one shelf.",
 primaryLabel: "Features",
 primaryHref: "/#features",
 secondaryLabel: "Install free",
 secondaryOnClick: openInstallDialog,
 accentColor: "#2563c6",
 },
 {
 image: "/media/features/hero-phone.jpg?v=1",
 alt: "Phone Companion beside a Mac workspace",
 title: "Companion",
 subtitle: "Control your Mac from your phone.",
 primaryLabel: "See plans",
 primaryHref: "#plans",
 secondaryLabel: "Install free",
 secondaryOnClick: openInstallDialog,
 accentColor: "#2563c6",
 },
];

export function NotchPanelLtrGallery() {
 return <AppleCarousel slides={SLIDES} autoplay delayMs={5200} cardHeight={560} />;
}
