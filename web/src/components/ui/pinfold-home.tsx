"use client";

import React, { useRef, useState } from "react";
import { AnimatePresence, motion } from "framer-motion";
import {
 ArrowRight,
 Check,
 ChevronDown,
 Copy,
 Globe2,
 Lock,
 Wifi,
 SlidersHorizontal,
 Smartphone,
 Clipboard,
 Shield,
 Cpu,
 Monitor,
 HardDrive,
 Share2,
 KeyRound,
 Volume2,
 Layers,
 FolderOpen,
 Mail,
 Play,
} from "lucide-react";
import { cn } from "@/lib/utils";

const BREW = "brew install --cask notchpanel/notchpanel/notchpanel";
const NPM = "npm install -g @notchpanel/notchpanel && notchpanel";
const POLAR =
 "https://buy.polar.sh/polar_cl_wA4HPvbp23HP83EzhjWAZaiet5o5WvTCyLLWj2Q6LnB";
const GITHUB = "https://github.com/NotchPanel/NotchPanel";

function openInstallDialog() {
 const dialog = document.getElementById("install");
 if (dialog && "showModal" in dialog) {
 (dialog as HTMLDialogElement).showModal();
 return;
 }
 window.location.hash = "install";
}

function GradientWord({ children }: { children: React.ReactNode }) {
 return (
 <span
 className="bg-clip-text text-transparent"
 style={{
 backgroundImage:
 "linear-gradient(105deg, #ff7438 0%, #f5a623 28%, #4CBB5E 55%, #3b82f6 78%, #60a5fa 100%)",
 }}
 >
 {children}
 </span>
 );
}

function Card({
 className,
 children,
 style,
}: {
 className?: string;
 children?: React.ReactNode;
 style?: React.CSSProperties;
}) {
 return (
 <div
 className={cn(
 "overflow-hidden rounded-[20px] border border-white/[0.14] bg-[#242424] shadow-[inset_0_1px_0_rgba(255,255,255,0.06)]",
 className
 )}
 style={style}
 >
 {children}
 </div>
 );
}

function AppleMark({ className }: { className?: string }) {
 return (
 <img
 src="/media/apple-black-logo.png?v=2"
 alt=""
 width={16}
 height={16}
 aria-hidden
 className={cn("h-3.5 w-3.5 shrink-0 object-contain", className)}
 />
 );
}

function BrandMark({ size = 32 }: { size?: number }) {
  return (
    <img
      src="/media/icon.png?v=7"
      alt=""
      width={size}
      height={size}
      className="rounded-[8px]"
      style={{ width: size, height: size }}
    />
  );
}

function BrandLockup({ className }: { className?: string }) {
  return (
    <img
      src="/media/new-logo-with-text.png?v=2"
      alt="NotchPanel"
      width={156}
      height={40}
      className={cn("h-8 w-auto object-contain object-left sm:h-9", className)}
    />
  );
}

/* ─── Nav ─────────────────────────────────────────────────────────── */

function Nav() {
  return (
    <header className="sticky top-0 z-50 border-b border-white/[0.06] bg-black/75 backdrop-blur-xl">
      <div
        aria-hidden
        className="h-px w-full"
        style={{
          background:
            "linear-gradient(90deg,#ff7438,#f5a623,#4CBB5E,#3b82f6,#9D7BF5,#ff7438)",
        }}
      />
      <div className="mx-auto flex h-14 max-w-[1120px] items-center justify-between px-5 sm:px-6">
        <a href="/" className="flex items-center no-underline" aria-label="NotchPanel home">
          <BrandLockup />
        </a>
 <nav className="hidden items-center gap-6 text-[13px] text-white/55 md:flex">
 <a href="#features" className="transition hover:text-white">
 Features
 </a>
 <a href="#modules" className="transition hover:text-white">
 Modules
 </a>
 <a href="#pricing" className="transition hover:text-white">
 Pricing
 </a>
 <a href="/help" className="transition hover:text-white">
 Help
 </a>
 <a href="#faq" className="transition hover:text-white">
 FAQ
 </a>
 <a href="/legal/terms" className="transition hover:text-white">
 Legal
 </a>
 </nav>
 <button
 type="button"
 onClick={openInstallDialog}
 className="inline-flex items-center gap-1.5 rounded-full bg-white px-3.5 py-1.5 text-[13px] font-semibold text-black transition hover:bg-white/90"
 >
 <AppleMark />
 Install
 <ArrowRight className="h-3.5 w-3.5" />
 </button>
 </div>
 </header>
 );
}

/* ─── Hero ────────────────────────────────────────────────────────── */

function HeroDots() {
 // Exact Pinfold Dots SVG: 22px grid + radial mask
 return (
 <div
 aria-hidden
 className="pointer-events-none absolute inset-x-0 top-0 z-0 h-[640px] overflow-hidden"
 >
 <svg
 xmlns="http://www.w3.org/2000/svg"
 width="1200"
 height="640"
 viewBox="0 0 1200 640"
 preserveAspectRatio="xMidYMin slice"
 className="h-full w-full"
 >
 <defs>
 <pattern
 id="np-hero-dots"
 width="22"
 height="22"
 patternUnits="userSpaceOnUse"
 >
 <circle cx="11" cy="11" r="1.1" fill="#fff" fillOpacity=".28" />
 </pattern>
 <radialGradient id="np-hero-dots-mask" cx="50%" cy="38%" r="62%">
 <stop offset="0" stopColor="#fff" stopOpacity="0" />
 <stop offset=".35" stopColor="#fff" stopOpacity=".25" />
 <stop offset=".7" stopColor="#fff" stopOpacity=".9" />
 <stop offset="1" stopColor="#fff" stopOpacity="0" />
 </radialGradient>
 <mask id="np-hero-dots-k">
 <rect width="1200" height="640" fill="url(#np-hero-dots-mask)" />
 </mask>
 </defs>
 <rect
 width="1200"
 height="640"
 fill="url(#np-hero-dots)"
 mask="url(#np-hero-dots-k)"
 />
 </svg>
 </div>
 );
}

const BRAND_RIM =
 "linear-gradient(90deg, #ff7438 0%, #ff7438 28%, #f5a623 42%, #4CBB5E 58%, #3b82f6 72%, #3b82f6 100%)";

/** Pinfold Glow: four color blobs behind the Mac lid (loopEffect mirror). */
function AtmosphereBlobs() {
  return (
    <motion.div
      aria-hidden
      className="pointer-events-none absolute inset-x-0 bottom-[-40px] z-0 flex h-[760px]"
      initial={{ opacity: 0.45, y: 12 }}
      animate={{ opacity: [0.45, 0.65, 0.45], y: [12, -8, 12], scale: [1, 1.06, 1] }}
      transition={{ duration: 7, repeat: Infinity, ease: [0.45, 0, 0.55, 1] }}
    >
      {[
        "radial-gradient(50% 50% at 50% 50%, rgba(255,116,56,0.3) 0%, rgba(255,116,56,0) 100%)",
        "radial-gradient(50% 50% at 50% 50%, rgba(245,166,35,0.18) 0%, rgba(245,166,35,0) 100%)",
        "radial-gradient(50% 50% at 50% 50%, rgba(76,187,94,0.16) 0%, rgba(76,187,94,0) 100%)",
        "radial-gradient(50% 50% at 50% 50%, rgba(59,130,246,0.32) 0%, rgba(59,130,246,0) 100%)",
      ].map((bg, i) => (
        <div
          key={i}
          className="h-full flex-1 origin-center"
          style={{ background: bg, transform: "scale(1.5)" }}
        />
      ))}
    </motion.div>
  );
}

/**
 * Pinfold Horizon / Planet behind the Mac lid.
 * Framer: Horizon absolute bottom −60px h-200 overflow visible;
 * Planet 2600×1100 radius 50%; Brand glow blur 36px; Brand rim −2px.
 */
function PlanetHorizon() {
  return (
    <div
      aria-hidden
      className="pointer-events-none absolute inset-x-0 bottom-[-60px] z-[1] h-[200px] overflow-visible"
    >
      {/* Soft pink atmospheric haze (Horizon Glow) */}
      <div
        className="absolute inset-x-0 top-[-260px] h-[560px]"
        style={{
          background:
            "radial-gradient(42% 50% at 50% 50%, rgba(240,214,214,0.7) 0%, rgba(190,140,144,0.4) 30%, rgba(146,112,116,0.15) 60%, rgba(15,16,17,0) 100%)",
        }}
      />
      <motion.div
        className="absolute left-1/2 top-0 h-[1100px] w-[2600px] -translate-x-1/2"
        initial={{ opacity: 0.9, y: 16 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 1, delay: 0.35, ease: [0.22, 1, 0.36, 1] }}
      >
        {/* Brand glow — soft rainbow atmosphere */}
        <div
          className="absolute left-0 top-[-14px] h-[1100px] w-[2600px] rounded-[50%] opacity-75"
          style={{ background: BRAND_RIM, filter: "blur(36px)" }}
        />
        {/* Brand rim — crisp rainbow edge */}
        <div
          className="absolute left-0 top-[-2px] h-[1100px] w-[2600px] rounded-[50%]"
          style={{ background: BRAND_RIM }}
        />
        {/* Dark planet body — same black as page so hero → features merges */}
        <div
          className="absolute left-0 top-0 h-[1100px] w-[2600px] rounded-[50%] bg-black"
          style={{
            boxShadow:
              "inset 0 1px 0 0 rgba(255,255,255,0.35), inset 0 24px 48px 0 rgba(255,255,255,0.06)",
          }}
        />
      </motion.div>
    </div>
  );
}

function InstallBox() {
 const [tab, setTab] = useState<"brew" | "npm">("brew");
 const [copied, setCopied] = useState(false);
 const cmd = tab === "brew" ? BREW : NPM;

 async function copy() {
 try {
 await navigator.clipboard.writeText(cmd);
 setCopied(true);
 window.setTimeout(() => setCopied(false), 1600);
 } catch {
 /* ignore */
 }
 }

 return (
 <div className="mx-auto mt-8 w-full max-w-[560px] overflow-hidden rounded-2xl border border-white/[0.1] bg-[#0d0d0d] text-left shadow-[0_0_0_1px_rgba(255,255,255,0.04)]">
 <div className="flex items-center justify-between border-b border-white/[0.06] px-3 py-2">
 <div className="flex gap-1 rounded-lg bg-white/[0.04] p-0.5 text-[12px]">
 {(["brew", "npm"] as const).map((t) => (
 <button
 key={t}
 type="button"
 onClick={() => setTab(t)}
 className={cn(
 "rounded-md px-2.5 py-1 font-medium capitalize transition",
 tab === t
 ? "bg-white/[0.1] text-white"
 : "text-white/45 hover:text-white/70"
 )}
 >
 {t}
 </button>
 ))}
 </div>
 <button
 type="button"
 onClick={copy}
 className="inline-flex items-center gap-1.5 rounded-md px-2 py-1 text-[12px] text-white/55 transition hover:bg-white/[0.06] hover:text-white"
 >
 {copied ? (
 <Check className="h-3.5 w-3.5" />
 ) : (
 <Copy className="h-3.5 w-3.5" />
 )}
 {copied ? "Copied" : "Copy"}
 </button>
 </div>
 <div className="flex items-center gap-2 px-4 py-3 font-mono text-[12.5px] text-white/85 sm:text-[13px]">
 <span className="text-white/35">$</span>
 <code className="truncate">{cmd}</code>
 </div>
 <p className="border-t border-white/[0.06] px-4 py-2.5 text-[11px] text-white/40">
 Free install · Apple silicon · macOS 14.4+ · Gatekeeper note in the
 install dialog
 </p>
 </div>
 );
}

/**
 * Pinfold MacBook Lid — metallic Rim + dark Bezel + Screen.
 * Same chassis as Pinfold, without the notch strip.
 */
function MacLid() {
  const videoRef = useRef<HTMLVideoElement>(null);
  const [playing, setPlaying] = useState(false);

  async function playDemo() {
    const el = videoRef.current;
    if (!el) return;
    try {
      el.controls = true;
      await el.play();
      setPlaying(true);
    } catch {
      /* autoplay policy / user gesture — controls still available */
      el.controls = true;
      setPlaying(true);
    }
  }

  return (
    <motion.div
      className="relative z-[2] mx-auto mt-10 w-full max-w-[1180px] sm:mt-14"
      initial={{ opacity: 0, y: 60 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 1, delay: 0.3, ease: [0.22, 1, 0.36, 1] }}
    >
      {/* Rim — phone radii 22/21/12, desktop 34/32/17 (Framer) */}
      <div
        className="overflow-hidden rounded-t-[22px] p-[1.5px] pb-0 sm:rounded-t-[34px]"
        style={{
          background:
            "linear-gradient(180deg, rgb(201,204,210) 0%, rgb(125,128,134) 1.2%, rgb(69,71,76) 6%, rgb(44,45,49) 30%, rgb(29,30,33) 100%)",
        }}
      >
        {/* Bezel — no notch */}
        <div
          className="overflow-hidden rounded-t-[21px] px-[7px] pt-[7px] sm:rounded-t-[32px] sm:px-4 sm:pt-4"
          style={{
            background: "linear-gradient(180deg, rgb(6,6,7) 0%, rgb(2,2,3) 30%)",
          }}
        >
          {/* Screen */}
          <div className="relative aspect-video overflow-hidden rounded-t-[12px] bg-black sm:rounded-t-[17px]">
            <video
              ref={videoRef}
              className="absolute inset-0 h-full w-full object-cover object-top"
              playsInline
              preload="metadata"
              poster="/media/product-demo-poster.jpg?v=8"
              onPlay={() => setPlaying(true)}
              onPause={() => setPlaying(false)}
              onEnded={() => setPlaying(false)}
            >
              <source src="/media/product-demo.mp4?v=8" type="video/mp4" />
            </video>
          </div>
        </div>
      </div>
      {/* Glare sweep across the lid */}
      <div
        aria-hidden
        className="pointer-events-none absolute inset-0 z-[1] rounded-t-[22px] sm:rounded-t-[34px]"
        style={{
          background:
            "linear-gradient(104deg, rgba(0,0,0,0) 36%, rgba(255,255,255,0.055) 45%, rgba(255,255,255,0.02) 52%, rgba(0,0,0,0) 60%)",
        }}
      />
      {/* Bottom black smoke — shorter on phone so the screen stays readable */}
      <div
        aria-hidden
        className="pointer-events-none absolute inset-x-0 bottom-0 z-[3] h-[90px] sm:h-[240px]"
        style={{
          background:
            "linear-gradient(180deg, rgba(0,0,0,0) 0%, rgba(0,0,0,0.4) 28%, rgba(0,0,0,0.78) 58%, rgba(0,0,0,0.96) 82%, #000 100%)",
        }}
      />
      {/* Play sits above the smoke so it stays clear */}
      {!playing && (
        <button
          type="button"
          onClick={playDemo}
          aria-label="Play product demo"
          className="absolute inset-0 z-[5] flex items-center justify-center"
        >
          <span className="absolute inset-[8px] rounded-t-[12px] bg-black/30 sm:inset-5 sm:rounded-t-[17px]" />
          <span className="relative inline-flex h-14 w-14 items-center justify-center rounded-full bg-white text-black shadow-[0_10px_40px_rgba(0,0,0,0.55)] ring-1 ring-black/10 transition hover:scale-105 sm:h-20 sm:w-20">
            <Play
              className="ml-0.5 h-7 w-7 fill-current sm:ml-1 sm:h-9 sm:w-9"
              strokeWidth={0}
            />
          </span>
        </button>
      )}
    </motion.div>
  );
}

function Hero() {
  return (
    <section className="relative overflow-hidden bg-black px-4 pb-0 pt-14 sm:px-5 sm:pt-20">
      <HeroDots />
      <AtmosphereBlobs />
      <PlanetHorizon />
      <div className="relative z-10 mx-auto max-w-[780px] text-center">
 <a
 href="#features"
 className="mb-7 inline-flex items-center gap-2 rounded-full border border-white/[0.1] bg-white/[0.04] px-3 py-1 text-[12px] text-white/70 no-underline transition hover:bg-white/[0.07]"
 >
 <span className="rounded-full bg-white px-1.5 py-px text-[10px] font-semibold uppercase tracking-wide text-black">
 New
 </span>
        MacBook notch app · macOS volume mixer
        </a>
        <h1 className="font-[family-name:var(--np-display)] text-[clamp(2.5rem,6.8vw,4.5rem)] font-extrabold leading-[1.02] tracking-[-0.045em] text-white">
          Share from the notch.
          <br />
          Reach <GradientWord>anyone.</GradientWord>
        </h1>
        <p className="mx-auto mt-5 max-w-[560px] text-[15px] leading-relaxed text-white/55 sm:text-[16px]">
          The MacBook notch app for password-gated Worldwide Share, a macOS
          volume mixer, and Dynamic Island-style controls. Install free with
          Homebrew - 10&nbsp;MB Share, or unlock 2&nbsp;GB with one $9 license.
        </p>
 <div className="mt-8 flex flex-wrap items-center justify-center gap-3">
 <button
 type="button"
 onClick={openInstallDialog}
 className="inline-flex items-center gap-2 rounded-full bg-white px-5 py-2.5 text-[14px] font-semibold text-black transition hover:bg-white/90"
 >
 <AppleMark className="h-4 w-4" />
 Install free
 <ArrowRight className="h-4 w-4" />
 </button>
 <a
 href="#pricing"
 className="inline-flex items-center gap-1.5 rounded-full border border-white/[0.12] bg-white/[0.04] px-4 py-2.5 text-[14px] font-medium text-white/75 no-underline transition hover:bg-white/[0.08] hover:text-white"
 >
 See plans
 <ArrowRight className="h-3.5 w-3.5" />
 </a>
 </div>
 <InstallBox />
 </div>
 <MacLid />
 </section>
 );
}

/* ─── Feature bento ───────────────────────────────────────────────── */

function FeatureBento() {
 return (
 <section id="features" className="relative z-[1] -mt-6 scroll-mt-20 bg-black px-5 pb-20 pt-14 sm:px-6 sm:pt-16">
 <div className="mx-auto max-w-[1100px]">
 <p className="mb-3 text-[13px] font-medium text-white/40">Features</p>
 <h2 className="max-w-[640px] font-[family-name:var(--np-display)] text-[clamp(1.75rem,4vw,2.6rem)] font-bold leading-[1.12] tracking-[-0.03em] text-white">
 Everything you share, right where you left it.
 </h2>
 <p className="mt-4 max-w-[560px] text-[15px] leading-relaxed text-white/50">
 NotchPanel keeps Worldwide Share, LAN transfers, mixer controls, and
 Companion in the Mac notch - password-gated links that expire on
 purpose.
 </p>

 <div className="mt-10 grid gap-4 md:grid-cols-2 lg:grid-cols-3">
 <Card className="relative p-0 lg:col-span-2 lg:row-span-2">
 <div
 aria-hidden
 className="absolute inset-0"
 style={{
 backgroundImage:
 "linear-gradient(180deg, rgba(36,36,36,0.55), rgba(36,36,36,0.92)), url(/media/pinfold/bento-1.jpg)",
 backgroundSize: "cover",
 backgroundPosition: "center",
 }}
 />
 <div
 aria-hidden
 className="absolute inset-0 opacity-90"
 style={{
 background:
 "radial-gradient(ellipse at 18% 0%, rgba(255,116,56,0.42), transparent 52%), radial-gradient(ellipse at 90% 80%, rgba(59,130,246,0.22), transparent 45%)",
 }}
 />
 <div className="relative p-6 sm:p-7">
 <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1] shadow-[inset_0_1px_0_rgba(255,255,255,0.12)]">
 <Globe2 className="h-4 w-4 text-[#ff7438]" />
 </div>
 <h3 className="text-[17px] font-semibold text-white">
 Worldwide Share
 </h3>
 <p className="mt-2 max-w-[42ch] text-[13.5px] leading-relaxed text-white/65">
 Drop a file in the notch, set a password, and get a link that
 works anywhere. Free pool is 10&nbsp;MB; a $9 license unlocks
 2&nbsp;GB.
 </p>
 <div className="mt-5 space-y-2.5">
 {[
 ["design-spec.pdf", "Password · 7 days", "Active"],
 ["demo-reel.mov", "2 GB plan · 3 days left", "Active"],
 ["notes.txt", "Revoked from tray", "Gone"],
 ["invoice.zip", "LAN Share · same Wi-Fi", "Local"],
 ].map(([title, meta, when]) => (
 <div
 key={title}
 className="flex items-center justify-between gap-3 rounded-xl border border-white/[0.12] bg-white/[0.08] px-3.5 py-2.5 backdrop-blur-sm"
 >
 <div className="min-w-0">
 <p className="truncate text-[13px] text-white">
 {title}
 </p>
 <p className="text-[11px] text-white/50">{meta}</p>
 </div>
 <span className="shrink-0 text-[11px] text-white/45">
 {when}
 </span>
 </div>
 ))}
 </div>
 </div>
 </Card>

 <Card
 className="relative p-6"
 style={{
 backgroundImage:
 "linear-gradient(165deg, rgba(36,36,36,0.82), rgba(36,36,36,0.96)), url(/media/pinfold/bento-2.jpg)",
 backgroundSize: "cover",
 backgroundPosition: "center",
 }}
 >
 <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1]">
 <Lock className="h-4 w-4 text-white/85" />
 </div>
 <h3 className="text-[16px] font-semibold text-white">
 Password unlock
 </h3>
 <p className="mt-2 text-[13px] leading-relaxed text-white/60">
 Recipients open the link in any browser, enter the password you
 set, and download. No account required on their side.
 </p>
 <div className="mt-4 rounded-xl border border-white/[0.12] bg-white/[0.08] p-3">
 <p className="text-[12px] text-white/55">Unlock transfer</p>
 <div className="mt-2 h-9 rounded-lg border border-white/[0.12] bg-white/[0.06] px-3 font-mono text-[12px] leading-9 text-white/45">
 ••••••••
 </div>
 <p className="mt-2 text-[11px] text-[#f5a623]">
 Download all when unlocked
 </p>
 </div>
 </Card>

 <Card
 className="relative p-6"
 style={{
 backgroundImage:
 "linear-gradient(165deg, rgba(36,36,36,0.82), rgba(36,36,36,0.96)), url(/media/pinfold/bento-3.jpg)",
 backgroundSize: "cover",
 backgroundPosition: "center",
 }}
 >
 <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1]">
 <Wifi className="h-4 w-4 text-white/85" />
 </div>
 <h3 className="text-[16px] font-semibold text-white">LAN Share</h3>
 <p className="mt-2 text-[13px] leading-relaxed text-white/60">
 Same Wi-Fi, no cloud quota. Fast local transfers when the Mac and
 recipient are on your network.
 </p>
 <ul className="mt-4 space-y-2">
 {[
 ["Office Wi-Fi", "Ready"],
 ["Guest network", "Off"],
 ["Unlimited size", "Local"],
 ].map(([name, n]) => (
 <li
 key={name}
 className="flex items-center justify-between rounded-lg bg-white/[0.08] px-3 py-2 text-[13px]"
 >
 <span className="text-white/85">{name}</span>
 <span className="text-white/45">{n}</span>
 </li>
 ))}
 </ul>
 </Card>

 <Card
 className="relative p-6"
 style={{
 backgroundImage:
 "linear-gradient(165deg, rgba(36,36,36,0.82), rgba(36,36,36,0.96)), url(/media/pinfold/bento-4.jpg)",
 backgroundSize: "cover",
 backgroundPosition: "center",
 }}
 >
 <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1]">
 <SlidersHorizontal className="h-4 w-4 text-white/85" />
 </div>
 <h3 className="text-[16px] font-semibold text-white">
 Per-app mixer
 </h3>
 <p className="mt-2 text-[13px] leading-relaxed text-white/60">
 Nudge Zoom down, keep Music up. Free includes a 30-day mixer trial;
 the license keeps it unlocked.
 </p>
 <div className="mt-4 space-y-2">
 {["Zoom", "Music", "Safari"].map((app, i) => (
 <div key={app} className="flex items-center gap-3">
 <span className="w-14 text-[12px] text-white/60">{app}</span>
 <div className="h-1.5 flex-1 rounded-full bg-white/[0.12]">
 <div
 className="h-1.5 rounded-full bg-white/80"
 style={{ width: `${[55, 80, 40][i]}%` }}
 />
 </div>
 </div>
 ))}
 </div>
 </Card>

      <Card className="p-6">
        <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1]">
          <Smartphone className="h-4 w-4 text-white/85" />
        </div>
        <h3 className="text-[16px] font-semibold text-white">Companion</h3>
        <p className="mt-2 text-[13px] leading-relaxed text-white/60">
          Scan a QR from the notch and adjust volume from your phone - works
          over notchpanel.com, not just LAN.
        </p>
        <div className="mt-4 flex flex-wrap gap-2">
          {["QR session", "Any network", "Live mixer"].map((t) => (
            <span
              key={t}
              className="rounded-full border border-white/[0.12] bg-white/[0.08] px-3 py-1 text-[12px] text-white/80"
            >
              {t}
            </span>
          ))}
        </div>
      </Card>

      <Card className="p-6">
        <div className="mb-3 inline-flex h-9 w-9 items-center justify-center rounded-xl bg-white/[0.1]">
          <Shield className="h-4 w-4 text-white/85" />
        </div>
        <h3 className="text-[16px] font-semibold text-white">
          Private by design
        </h3>
        <p className="mt-2 text-[13px] leading-relaxed text-white/60">
          Active shares live in the tray - copy, revoke, or delete anytime.
          Passwords are hashed, files expire, and we don’t sell transfers.
        </p>
        <ul className="mt-4 space-y-2 text-[13px]">
          {[
            ["Salted password hash", "Stored"],
            ["File bytes", "Temporary"],
            ["Ad trackers on unlock", "None"],
          ].map(([app, s]) => (
            <li
              key={app}
              className="flex items-center justify-between rounded-lg bg-white/[0.08] px-3 py-2"
            >
              <span className="text-white/85">{app}</span>
              <span className="text-white/45">{s}</span>
            </li>
          ))}
        </ul>
      </Card>
    </div>
 </div>
 </section>
 );
}

/* ─── Modules ─────────────────────────────────────────────────────── */

const MODULES = [
 {
 icon: Share2,
 title: "Worldwide Share",
 body: "Password links from the notch to anyone online.",
 },
 {
 icon: Wifi,
 title: "LAN Share",
 body: "Same network, no cloud quota, unlimited size.",
 },
 {
 icon: Volume2,
 title: "Mixer",
 body: "Per-app volume without leaving the notch.",
 },
 {
 icon: Smartphone,
 title: "Companion",
 body: "Phone remote for mixer over the public relay.",
 },
 {
 icon: FolderOpen,
 title: "Shelf",
 body: "Files staged for share, drag, or quick open.",
 },
 {
 icon: KeyRound,
 title: "Activation",
 body: "Paste a Polar license under Help → Activation.",
 },
 {
 icon: Mail,
 title: "Share email",
 body: "Optional notify when a transfer is ready.",
 },
 {
 icon: Layers,
 title: "Menu bar fallback",
 body: "Works even when the notch UI is unavailable.",
 },
];

function Modules() {
 return (
 <section id="modules" className="scroll-mt-20 px-5 py-16 sm:px-6">
 <div className="mx-auto max-w-[1100px]">
 <h2 className="max-w-[560px] font-[family-name:var(--np-display)] text-[clamp(1.6rem,3.5vw,2.35rem)] font-bold leading-[1.15] tracking-[-0.03em] text-white">
 Built for people who live in the notch.
 </h2>
 <p className="mt-4 max-w-[520px] text-[15px] leading-relaxed text-white/50">
 Share, mixer, Companion, and shelf modules sit together - open what
 you need without another floating window.
 </p>
 <div className="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
 {MODULES.map(({ icon: Icon, title, body }) => (
 <Card key={title} className="p-5">
 <Icon className="h-4 w-4 text-white/50" />
 <h3 className="mt-3 text-[14px] font-semibold text-white">
 {title}
 </h3>
 <p className="mt-1.5 text-[12.5px] leading-relaxed text-white/45">
 {body}
 </p>
 </Card>
 ))}
 </div>
 </div>
 </section>
 );
}

/* ─── Workflow / quotas ───────────────────────────────────────────── */

function Workflow() {
 return (
 <section className="px-5 py-16 sm:px-6">
 <div className="mx-auto max-w-[1100px]">
 <h2 className="max-w-[560px] font-[family-name:var(--np-display)] text-[clamp(1.6rem,3.5vw,2.35rem)] font-bold tracking-[-0.03em] text-white">
 Quotas that stay honest.
 </h2>
 <p className="mt-4 max-w-[520px] text-[15px] text-white/50">
 Free starts at 10&nbsp;MB worldwide. One $9 Polar license unlocks
 2&nbsp;GB and keeps the mixer. LAN Share stays unlimited either way.
 </p>
 <div className="mt-10 grid gap-4 sm:grid-cols-2">
 <Card className="p-6">
 <h3 className="text-[16px] font-semibold text-white">Free Personal</h3>
 <p className="mt-2 text-[13px] text-white/50">
 Homebrew install, 10&nbsp;MB active Share pool, 10&nbsp;MB per
 file, 30-day mixer trial.
 </p>
 <ul className="mt-4 space-y-2 text-[13px]">
 {[
 ["Worldwide Share", "10 MB"],
 ["Mixer trial", "30 days"],
 ["LAN Share", "Unlimited"],
 ].map(([a, b]) => (
 <li
 key={a}
 className="flex items-center justify-between gap-3 rounded-lg bg-white/[0.04] px-3 py-2"
 >
 <span className="text-white/75">{a}</span>
 <span className="text-white/40">{b}</span>
 </li>
 ))}
 </ul>
 </Card>
 <Card
 className="p-6"
 style={{
 background:
 "radial-gradient(ellipse at 50% 120%, rgba(255,116,56,0.22), transparent 55%), #141414",
 }}
 >
 <h3 className="text-[16px] font-semibold text-white">
 License · $9 once
 </h3>
 <p className="mt-2 text-[13px] text-white/50">
 Pay once on Polar, paste the key in Help → Activation. Up to 3
 Macs.
 </p>
 <ul className="mt-4 space-y-2 text-[13px]">
 {[
 ["Worldwide Share", "2 GB"],
 ["Mixer", "Unlocked"],
 ["Macs", "Up to 3"],
 ].map(([a, b]) => (
 <li
 key={a}
 className="flex items-center justify-between gap-3 rounded-lg bg-white/[0.04] px-3 py-2"
 >
 <span className="text-white/75">{a}</span>
 <span className="text-white/40">{b}</span>
 </li>
 ))}
 </ul>
 </Card>
 <Card className="p-6 sm:col-span-2">
 <h3 className="text-[16px] font-semibold text-white">
 Allow NotchPanel on your Mac
 </h3>
 <p className="mt-2 text-[13px] text-white/50">
 DMG installs need Gatekeeper approval the first time: right-click →
 Open, or System Settings → Privacy &amp; Security → Open Anyway.
 Homebrew clears quarantine for you.
 </p>
 </Card>
 </div>
 </div>
 </section>
 );
}

/* ─── Small things ────────────────────────────────────────────────── */

const SMALL = [
 {
 icon: Cpu,
 title: "Apple silicon",
 body: "Native build for modern Macs.",
 },
 {
 icon: Monitor,
 title: "macOS 14.4+",
 body: "Sonoma and later, notch-aware UI.",
 },
 {
 icon: Layers,
 title: "Menu bar fallback",
 body: "Still useful when the notch panel isn’t available.",
 },
 {
 icon: HardDrive,
 title: "Light footprint",
 body: "Menu-bar app - no bulky Electron shell.",
 },
 {
 icon: Shield,
 title: "Revoke anytime",
 body: "Delete a share from the tray; cloud objects go with it.",
 },
 {
 icon: Globe2,
 title: "Works offline for LAN",
 body: "Local transfers don’t need notchpanel.com.",
 },
 {
 icon: KeyRound,
 title: "One-time Polar key",
 body: "$9 unlocks Share + mixer - no monthly toggle.",
 },
 {
 icon: Clipboard,
 title: "Copy share link",
 body: "One click from the tray into Messages or Mail.",
 },
];

function SmallThings() {
 return (
 <section className="px-5 py-16 sm:px-6">
 <div className="mx-auto max-w-[1100px]">
 <h2 className="font-[family-name:var(--np-display)] text-[clamp(1.6rem,3.5vw,2.25rem)] font-bold tracking-[-0.03em] text-white">
 And the small things.
 </h2>
 <div className="mt-10 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
 {SMALL.map(({ icon: Icon, title, body }) => (
 <div
 key={title}
 className="flex items-start gap-3 rounded-xl border border-white/[0.08] bg-[#141414] px-4 py-3.5"
 >
 <Icon className="mt-0.5 h-4 w-4 shrink-0 text-white/45" />
 <div>
 <p className="text-[13px] font-semibold text-white">{title}</p>
 <p className="mt-1 text-[12px] leading-relaxed text-white/45">
 {body}
 </p>
 </div>
 </div>
 ))}
 </div>
 </div>
 </section>
 );
}

/* ─── FAQ ─────────────────────────────────────────────────────────── */

const FAQ = [
 {
 q: "How do I install NotchPanel?",
 a: "Recommended: brew install --cask notchpanel/notchpanel/notchpanel. Also npm, GitHub releases, or NotchPanel.dmg. DMG users must allow the app on first open (right-click → Open).",
 },
 {
 q: "What are the Share limits?",
 a: "Free worldwide Share: 10 MB active pool and 10 MB per file. With a valid Polar license: 2 GB pool. LAN Share is unlimited on both.",
 },
 {
 q: "Is the license a subscription?",
 a: "No. Polar checkout is $9 once. Paste the key under Help → Activation. Up to 3 Macs per personal license.",
 },
 {
 q: "What’s the difference between LAN and Worldwide Share?",
 a: "Worldwide Share uploads to notchpanel.com with a password link. LAN Share stays on your Wi‑Fi - faster, no cloud quota, recipient must be on the same network.",
 },
 {
 q: "Will Gatekeeper block the app?",
 a: "Until Developer ID notarization ships, macOS may warn on first open of a DMG install. Homebrew’s postflight clears quarantine. Always prefer right-click → Open if prompted.",
 },
 {
 q: "Does Companion need the same Wi‑Fi?",
 a: "No. Companion sessions relay through notchpanel.com, so your phone can adjust mixer levels from another network while the Mac session is running.",
 },
 {
 q: "Is there a team / enterprise plan?",
 a: "Yes. Volume licensing and larger Share pools - contact sales@notchpanel.com or visit /enterprise.",
 },
 {
 q: "How do I delete a share?",
 a: "Open the Share tray in the app and delete the transfer. That removes the cloud object and stops the unlock link.",
 },
];

function Faq() {
 const [open, setOpen] = useState<number | null>(0);
 return (
 <section id="faq" className="scroll-mt-20 px-5 py-16 sm:px-6">
 <div className="mx-auto max-w-[720px]">
 <h2 className="font-[family-name:var(--np-display)] text-[clamp(1.6rem,3.5vw,2.25rem)] font-bold tracking-[-0.03em] text-white">
 Questions, answered.
 </h2>
 <p className="mt-3 text-[14px] text-white/45">
 Something else? Write to{" "}
 <a
 href="mailto:support@notchpanel.com"
 className="text-white/70 underline-offset-2 hover:underline"
 >
 support@notchpanel.com
 </a>{" "}
 and a person will reply.
 </p>
 <div className="mt-8 divide-y divide-white/[0.08] border-y border-white/[0.08]">
 {FAQ.map((item, i) => {
 const isOpen = open === i;
 return (
 <div key={item.q}>
 <button
 type="button"
 onClick={() => setOpen(isOpen ? null : i)}
 className="flex w-full items-center justify-between gap-4 py-4 text-left"
 >
 <span className="text-[15px] font-medium text-white">
 {item.q}
 </span>
 <ChevronDown
 className={cn(
 "h-4 w-4 shrink-0 text-white/40 transition",
 isOpen && "rotate-180"
 )}
 />
 </button>
 <AnimatePresence initial={false}>
 {isOpen && (
 <motion.div
 initial={{ height: 0, opacity: 0 }}
 animate={{ height: "auto", opacity: 1 }}
 exit={{ height: 0, opacity: 0 }}
 transition={{ duration: 0.2 }}
 className="overflow-hidden"
 >
 <p className="pb-4 text-[14px] leading-relaxed text-white/50">
 {item.a}
 </p>
 </motion.div>
 )}
 </AnimatePresence>
 </div>
 );
 })}
 </div>
 </div>
 </section>
 );
}

/* ─── Pricing ─────────────────────────────────────────────────────── */

function Pricing() {
 const plans = [
 {
 name: "Personal",
 price: "Free",
 period: "Homebrew or DMG",
 desc: "10 MB Share, 30-day mixer trial, LAN unlimited.",
 cta: "Install free",
 action: "install" as const,
 primary: false,
 features: [
 "brew install --cask notchpanel…",
 "10 MB worldwide Share",
 "30-day mixer trial",
 "LAN Share unlimited",
 "Companion QR remote",
 ],
 },
 {
 name: "License",
 price: "$9",
 period: "one-time · up to 3 Macs",
 desc: "2 GB Share, full mixer, Polar checkout.",
 cta: "Buy license",
 action: "polar" as const,
 primary: true,
 badge: "Most chosen",
 features: [
 "Everything in Personal",
 "2 GB worldwide Share",
 "Mixer unlocked",
 "Up to 3 Macs",
 "Paste key in Help → Activation",
 ],
 },
 {
 name: "Enterprise",
 price: "Custom",
 period: "teams & fleets",
 desc: "Volume seats, larger Share pools, rollout help.",
 cta: "Contact sales",
 action: "enterprise" as const,
 primary: false,
 features: [
 "Multi-seat licensing",
 "Larger Share pools",
 "IT onboarding help",
 "Invoice / PO when needed",
 "sales@notchpanel.com",
 ],
 },
 ];

 function onCta(action: "install" | "polar" | "enterprise") {
 if (action === "install") openInstallDialog();
 else if (action === "polar") window.location.href = POLAR;
 else window.location.href = "/enterprise";
 }

 return (
 <section id="pricing" className="scroll-mt-20 px-5 py-16 sm:px-6">
 <div id="license" className="relative -top-20 h-0 w-0 overflow-hidden" aria-hidden="true" />
 <div className="mx-auto max-w-[1100px]">
 <div className="mx-auto max-w-[560px] text-center">
 <h2 className="font-[family-name:var(--np-display)] text-[clamp(1.75rem,4vw,2.5rem)] font-bold tracking-[-0.03em] text-white">
 Simple pricing. Install free.
 </h2>
 <p className="mt-3 text-[15px] text-white/50">
 Start with Homebrew. Upgrade once when you need 2&nbsp;GB Share - 
 no monthly toggle, no fake trial card.
 </p>
 </div>

 <div className="mt-10 grid gap-4 lg:grid-cols-3">
 {plans.map((p) => (
 <Card
 key={p.name}
 className={cn(
 "relative flex flex-col p-6",
 p.primary && "border-white/[0.14]"
 )}
 style={
 p.primary
 ? {
 background:
 "radial-gradient(ellipse at 50% 120%, rgba(255,116,56,0.32), transparent 55%), #2a2a2a",
 }
 : undefined
 }
 >
 {p.badge && (
 <span className="absolute right-5 top-5 rounded-full bg-white px-2 py-0.5 text-[11px] font-semibold text-black">
 {p.badge}
 </span>
 )}
 <p className="text-[14px] font-medium text-white/70">{p.name}</p>
 <p className="mt-3 font-[family-name:var(--np-display)] text-[42px] font-bold tracking-tight text-white">
 {p.price}
 </p>
 <p className="text-[12px] text-white/40">{p.period}</p>
 <p className="mt-3 text-[13px] text-white/55">{p.desc}</p>
 <button
 type="button"
 onClick={() => onCta(p.action)}
 className={cn(
 "mt-5 inline-flex items-center justify-center gap-1.5 rounded-full px-4 py-2.5 text-[13px] font-semibold transition",
 p.primary
 ? "bg-white text-black hover:bg-white/90"
 : "border border-white/[0.1] bg-white/[0.06] text-white hover:bg-white/[0.1]"
 )}
 >
 {p.action === "install" && <AppleMark />}
 {p.cta}
 {p.primary && <ArrowRight className="h-3.5 w-3.5" />}
 </button>
 <ul className="mt-6 space-y-2.5 border-t border-white/[0.08] pt-5">
 {p.features.map((f) => (
 <li
 key={f}
 className="flex items-start gap-2 text-[13px] text-white/70"
 >
 <Check
 className={cn(
 "mt-0.5 h-3.5 w-3.5 shrink-0",
 p.primary ? "text-[#4CBB5E]" : "text-white/45"
 )}
 />
 {f}
 </li>
 ))}
 </ul>
 </Card>
 ))}
 </div>
 <p className="mx-auto mt-8 max-w-[520px] text-center text-[13px] text-white/40">
 Checkout via Polar. Paste the license key in the Mac app under Help →
 Activation.
 </p>
 </div>
 </section>
 );
}

/* ─── Final CTA + Footer ──────────────────────────────────────────── */

function FinalCta() {
 return (
 <section className="px-5 pb-10 pt-8 sm:px-6">
 <div className="relative mx-auto max-w-[1100px] overflow-hidden rounded-[28px] border border-white/[0.14] bg-[#242424] px-6 py-16 text-center sm:px-10">
 <div
 aria-hidden
 className="pointer-events-none absolute inset-x-0 bottom-0 h-48 opacity-80"
 style={{
 background:
 "radial-gradient(ellipse at 50% 100%, rgba(255,116,56,0.45), transparent 65%)",
 }}
 />
 <div className="relative">
 <h2 className="font-[family-name:var(--np-display)] text-[clamp(1.9rem,4.5vw,3rem)] font-bold tracking-[-0.035em] text-white">
 Share from the notch.{" "}
 <GradientWord>Install free.</GradientWord>
 </h2>
 <p className="mx-auto mt-4 max-w-[480px] text-[15px] text-white/50">
 Worldwide Share, LAN, mixer, and Companion in one Mac notch app. Start
 with Homebrew - upgrade to 2&nbsp;GB when you need it.
 </p>
 <div className="mt-8 flex flex-wrap items-center justify-center gap-3">
 <button
 type="button"
 onClick={openInstallDialog}
 className="inline-flex items-center gap-2 rounded-full bg-white px-5 py-2.5 text-[14px] font-semibold text-black transition hover:bg-white/90"
 >
 <AppleMark className="h-4 w-4" />
 Install free
 <ArrowRight className="h-4 w-4" />
 </button>
 <a
 href="#pricing"
 className="inline-flex items-center gap-1.5 px-2 py-2 text-[14px] font-medium text-white/60 no-underline transition hover:text-white"
 >
 Compare plans
 <ArrowRight className="h-3.5 w-3.5" />
 </a>
 </div>
 <p className="mt-5 text-[12px] text-white/35">
 macOS 14.4+ · Apple silicon · notchpanel.com
 </p>
 </div>
 </div>
 </section>
 );
}

const PRODUCT_HUNT_URL =
  "https://www.producthunt.com/products/notchpanel?utm_source=badge-launching&utm_medium=badge&utm_campaign=badge-notchpanel";

/** Product Hunt mark (official circle + P). */
function ProductHuntMark({ size = 28 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 40 40"
      aria-hidden="true"
      className="shrink-0"
    >
      <path
        d="M40 20c0 11.046-8.954 20-20 20S0 31.046 0 20 8.954 0 20 0s20 8.954 20 20"
        fill="#FF6154"
      />
      <path
        d="M22.667 20H17v-6h5.667a3 3 0 0 1 0 6m0-10H13v20h4v-6h5.667a7 7 0 0 0 0-14"
        fill="#fff"
      />
    </svg>
  );
}

/** Footer badge. Launch day: Dec 18 2026 12:01 AM PT. After launch, switch the label to "Featured on". */
function ProductHuntBadge() {
  return (
    <a
      href={PRODUCT_HUNT_URL}
      target="_blank"
      rel="noopener noreferrer"
      aria-label="NotchPanel on Product Hunt, launching December 18"
      className="group inline-flex items-center gap-3 rounded-[14px] border border-white/[0.14] bg-[#242424] py-2 pl-2.5 pr-4 no-underline shadow-[inset_0_1px_0_rgba(255,255,255,0.06)] transition hover:border-[#FF6154]/60 hover:bg-[#2b2b2b]"
    >
      <ProductHuntMark size={30} />
      <span className="flex flex-col leading-tight">
        <span className="text-[9.5px] font-semibold uppercase tracking-[0.1em] text-white/45 transition group-hover:text-[#FF6154]">
          Launching on
        </span>
        <span className="font-[family-name:var(--np-display)] text-[14px] font-semibold text-white">
          Product Hunt
        </span>
      </span>
      <span className="ml-1 flex flex-col items-center rounded-[8px] border border-white/[0.12] bg-black/40 px-2 py-1 leading-none">
        <span className="text-[8.5px] font-semibold uppercase tracking-[0.08em] text-[#FF6154]">
          Dec
        </span>
        <span className="mt-0.5 text-[13px] font-semibold text-white">18</span>
      </span>
    </a>
  );
}

/** Fazier launch badge (required backlink for the free Fazier plan). */
function FazierBadge() {
  return (
    <a
      href="https://fazier.com/launches/notchpanel"
      target="_blank"
      rel="noopener"
      aria-label="NotchPanel launched on Fazier"
      className="inline-flex shrink-0 items-center transition hover:opacity-90"
    >
      <img
        src="https://fazier.com/api/v1//public/badges/launch_badges.svg?badge_type=launched&theme=dark"
        alt="Launched on Fazier"
        width={103}
        height={44}
        loading="lazy"
        className="block h-10 w-auto"
      />
    </a>
  );
}

/** LaunchIgniter badge (required for free LaunchIgniter launches). */
function LaunchIgniterBadge() {
  return (
    <a
      href="https://launchigniter.com/product/notchpanel?ref=badge-notchpanel"
      target="_blank"
      rel="noopener noreferrer"
      aria-label="NotchPanel on LaunchIgniter"
      className="inline-flex shrink-0 items-center transition hover:opacity-90"
    >
      <img
        src="https://launchigniter.com/api/badge/notchpanel?theme=dark"
        alt="Featured on LaunchIgniter"
        width={212}
        height={55}
        loading="lazy"
        className="block h-10 w-auto"
      />
    </a>
  );
}

function SiteFooter() {
  return (
    <footer className="border-t border-white/[0.08] px-5 pb-10 pt-12 sm:px-6">
      <div className="mx-auto flex max-w-[1100px] flex-col gap-10 lg:grid lg:grid-cols-[minmax(280px,1.35fr)_repeat(3,1fr)] lg:gap-10">
        <div className="min-w-0">
          <a href="/" className="inline-flex items-center gap-2.5 no-underline">
            <BrandMark size={32} />
            <span className="font-[family-name:var(--np-display)] text-[15px] font-semibold text-white">
              NotchPanel
            </span>
          </a>
          <p className="mt-3 max-w-[280px] text-[13px] leading-relaxed text-white/45">
            Share from the Mac notch. Reach anyone.
          </p>
          <button
            type="button"
            onClick={openInstallDialog}
            className="mt-5 inline-flex items-center gap-1.5 rounded-full bg-white px-3.5 py-1.5 text-[13px] font-semibold text-black transition hover:bg-white/90"
          >
            <AppleMark />
            Install
            <ArrowRight className="h-3.5 w-3.5" />
          </button>
          <div className="mt-5 flex flex-col items-start gap-3">
            <ProductHuntBadge />
            <div className="flex flex-nowrap items-center gap-2.5">
              <FazierBadge />
              <LaunchIgniterBadge />
            </div>
          </div>
        </div>

        <div className="grid grid-cols-1 gap-8 sm:grid-cols-3 lg:contents">
          <div>
            <p className="text-[11px] font-semibold uppercase tracking-[0.08em] text-white">
              Product
            </p>
            <ul className="mt-3 flex flex-col gap-2 text-[13px]">
              <li>
                <a
                  href="#features"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Features
                </a>
              </li>
              <li>
                <a
                  href="#pricing"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Pricing
                </a>
              </li>
              <li>
                <a
                  href="/enterprise"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Enterprise
                </a>
              </li>
              <li>
                <a
                  href={GITHUB}
                  className="block text-white/50 no-underline hover:text-white"
                >
                  GitHub
                </a>
              </li>
            </ul>
          </div>
          <div>
            <p className="text-[11px] font-semibold uppercase tracking-[0.08em] text-white">
              Help
            </p>
            <ul className="mt-3 flex flex-col gap-2 text-[13px]">
              <li>
                <a
                  href="#faq"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  FAQ
                </a>
              </li>
              <li>
                <a
                  href="/help"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Help Center
                </a>
              </li>
              <li>
                <a
                  href="/accessibility"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Accessibility
                </a>
              </li>
              <li>
                <a
                  href="mailto:support@notchpanel.com"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Support
                </a>
              </li>
            </ul>
          </div>
          <div>
            <p className="text-[11px] font-semibold uppercase tracking-[0.08em] text-white">
              Legal
            </p>
            <ul className="mt-3 flex flex-col gap-2 text-[13px]">
              <li>
                <a
                  href="/legal/privacy"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Privacy
                </a>
              </li>
              <li>
                <a
                  href="/legal/privacy-choices"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Privacy choices
                </a>
              </li>
              <li>
                <a
                  href="/legal/terms"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Terms
                </a>
              </li>
              <li>
                <a
                  href="/legal/principles-of-content-protection"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Content protection
                </a>
              </li>
              <li>
                <a
                  href="/report"
                  className="block text-white/50 no-underline hover:text-white"
                >
                  Report a transfer
                </a>
              </li>
            </ul>
          </div>
        </div>
      </div>
      <div className="mx-auto mt-10 flex max-w-[1100px] flex-col gap-2 border-t border-white/[0.08] pt-6 text-[12px] text-white/35 sm:flex-row sm:flex-wrap sm:items-center sm:justify-between sm:gap-3">
        <p>© 2026 NotchPanel · notchpanel.com</p>
        <p>macOS 14.4+ · Apple silicon</p>
      </div>
    </footer>
  );
}

export function PinfoldHome() {
 return (
 <div
 className="min-h-screen bg-black text-white antialiased"
 style={
 {
 "--np-display": '"Plus Jakarta Sans", Inter, system-ui, sans-serif',
 fontFamily: "Inter, system-ui, sans-serif",
 } as React.CSSProperties
 }
 >
 <Nav />
 <Hero />
 <FeatureBento />
 <Modules />
 <Workflow />
 <SmallThings />
 <Faq />
 <Pricing />
 <FinalCta />
 <SiteFooter />
 </div>
 );
}
