"use client";

import React, { useEffect, useRef, useState } from "react";
import { motion, useReducedMotion } from "framer-motion";
import { Pause, Play } from "lucide-react";

function cn(...classes: Array<string | false | null | undefined>): string {
 return classes.filter(Boolean).join(" ");
}

export interface AppleCarouselSlide {
 image: string;
 alt?: string;
 title: string;
 subtitle: string;
 /** Outline CTA (left) - e.g. Buy */
 primaryLabel?: string;
 primaryHref?: string;
 primaryOnClick?: () => void;
 /** Filled CTA (right) - e.g. Learn more */
 secondaryLabel?: string;
 secondaryHref?: string;
 secondaryOnClick?: () => void;
 accentColor?: string;
}

export interface AppleCarouselProps {
 slides: AppleCarouselSlide[];
 className?: string;
 autoplay?: boolean;
 delayMs?: number;
 cardHeight?: number;
 gap?: number;
 radius?: number;
}

function Cta({
 label,
 href,
 onClick,
 variant,
 accent,
}: {
 label: string;
 href?: string;
 onClick?: () => void;
 variant: "outline" | "filled";
 accent: string;
}) {
 const className = cn(
 "inline-flex h-[44px] items-center justify-center rounded-full px-5 text-[14px] font-semibold tracking-[-0.01em] transition hover:opacity-90",
 variant === "filled" && "text-white",
 variant === "outline" && "border bg-transparent"
 );
 const style =
 variant === "filled"
 ? { background: accent }
 : { borderColor: "rgba(255,255,255,0.85)", color: "#F5F5F7" };

 if (href) {
 return (
 <a href={href} className={className} style={style}>
 {label}
 </a>
 );
 }
 return (
 <button type="button" onClick={onClick} className={className} style={style}>
 {label}
 </button>
 );
}

export function AppleCarousel({
 slides,
 className,
 autoplay = true,
 delayMs = 5000,
 cardHeight = 560,
 gap = 22,
 radius = 30,
}: AppleCarouselProps) {
 const reducedMotion = Boolean(useReducedMotion());
 const count = slides.length;
 const [active, setActive] = useState(0);
 const [playing, setPlaying] = useState(autoplay && !reducedMotion);
 const [hovered, setHovered] = useState(false);
 const [visible, setVisible] = useState(true);
 const [width, setWidth] = useState(1200);
 const rootRef = useRef<HTMLElement | null>(null);
 const touchX = useRef<number | null>(null);

 const go = (next: number) => {
 if (count <= 0) return;
 setActive(((next % count) + count) % count);
 };

 useEffect(() => {
 const el = rootRef.current;
 if (!el) return;
 const sync = () => setWidth(el.clientWidth || window.innerWidth);
 sync();
 const ro = typeof ResizeObserver !== "undefined" ? new ResizeObserver(sync) : null;
 ro?.observe(el);
 window.addEventListener("resize", sync, { passive: true });
 return () => {
 ro?.disconnect();
 window.removeEventListener("resize", sync);
 };
 }, []);

 useEffect(() => {
 const el = rootRef.current;
 if (!el || typeof IntersectionObserver === "undefined") return;
 const obs = new IntersectionObserver(
 ([entry]) => setVisible(entry.isIntersecting),
 { threshold: 0.08 }
 );
 obs.observe(el);
 return () => obs.disconnect();
 }, []);

 useEffect(() => {
 if (!playing || hovered || !visible || reducedMotion || count <= 1) return;
 const id = window.setTimeout(() => go(active + 1), delayMs);
 return () => window.clearTimeout(id);
 }, [playing, hovered, visible, reducedMotion, delayMs, count, active]);

 // Card peeks the next slide (~88% of container on desktop).
 const padding = width < 640 ? 16 : 24;
 const available = Math.max(280, width - padding * 2);
 const cardWidth =
 width < 720 ? available : Math.min(available, Math.round(available * 0.88));
 const step = cardWidth + gap;
 const translate = padding + (available - cardWidth) / 2 - active * step;
 const height =
 width < 640
 ? Math.min(cardHeight, Math.max(380, width * 1.05))
 : width < 1024
 ? Math.min(cardHeight, 520)
 : cardHeight;

 return (
 <section
 ref={rootRef as React.RefObject<HTMLElement>}
 className={cn("relative w-full overflow-hidden bg-[#f5f5f7] py-10 sm:py-14", className)}
 aria-roledescription="carousel"
 aria-label="Product features"
 onMouseEnter={() => setHovered(true)}
 onMouseLeave={() => setHovered(false)}
 >
 <div
 className="relative"
 onTouchStart={(e) => {
 touchX.current = e.changedTouches[0]?.clientX ?? null;
 }}
 onTouchEnd={(e) => {
 const start = touchX.current;
 const end = e.changedTouches[0]?.clientX;
 touchX.current = null;
 if (start == null || end == null) return;
 const dx = end - start;
 if (Math.abs(dx) < 40) return;
 go(active + (dx < 0 ? 1 : -1));
 }}
 >
 <motion.div
 className="flex will-change-transform"
 style={{ gap }}
 animate={{ x: translate }}
 transition={
 reducedMotion
 ? { duration: 0 }
 : { type: "tween", duration: 0.75, ease: [0.22, 1, 0.36, 1] }
 }
 >
 {slides.map((slide, index) => {
 const accent = slide.accentColor || "#2563c6";
 const on = index === active;
 return (
 <article
 key={`${slide.title}-${index}`}
 aria-hidden={!on}
 className="relative shrink-0 overflow-hidden bg-black"
 style={{
 width: cardWidth,
 height,
 borderRadius: radius,
 }}
 >
 <img
 src={slide.image}
 alt={slide.alt || slide.title}
 draggable={false}
 className="absolute inset-0 h-full w-full object-cover object-center"
 loading={index < 2 ? "eager" : "lazy"}
 decoding="async"
 />
 <div
 aria-hidden="true"
 className="pointer-events-none absolute inset-0 bg-gradient-to-b from-black/55 via-black/15 to-black/60"
 />

 <div className="absolute inset-x-0 top-0 z-10 p-7 sm:p-9 md:p-11">
 <h2 className="max-w-[18ch] text-balance text-[32px] font-semibold leading-[1.05] tracking-[-0.04em] text-[#F5F5F7] sm:text-[44px] md:text-[52px]">
 {slide.title}
 </h2>
 <p className="mt-2 max-w-[34ch] text-[17px] font-normal leading-snug tracking-[-0.01em] text-[#F5F5F7]/90 sm:text-[22px] md:text-[26px]">
 {slide.subtitle}
 </p>
 </div>

 {(slide.primaryLabel || slide.secondaryLabel) && (
 <div className="absolute inset-x-0 bottom-0 z-10 flex flex-wrap items-center justify-end gap-3 p-7 sm:p-9 md:p-11">
 {slide.primaryLabel ? (
 <Cta
 label={slide.primaryLabel}
 href={slide.primaryHref}
 onClick={slide.primaryOnClick}
 variant="outline"
 accent={accent}
 />
 ) : null}
 {slide.secondaryLabel ? (
 <Cta
 label={slide.secondaryLabel}
 href={slide.secondaryHref}
 onClick={slide.secondaryOnClick}
 variant="filled"
 accent={accent}
 />
 ) : null}
 </div>
 )}
 </article>
 );
 })}
 </motion.div>
 </div>

 <div className="mt-6 flex items-center justify-center gap-3 px-4">
 <div
 className="inline-flex items-center gap-2 rounded-full bg-[#e8e8ed] px-3 py-2"
 role="tablist"
 aria-label="Slides"
 >
 {slides.map((slide, i) => {
 const on = i === active;
 return (
 <button
 key={`dot-${slide.title}-${i}`}
 type="button"
 role="tab"
 aria-selected={on}
 aria-label={`Go to slide ${i + 1}: ${slide.title}`}
 onClick={() => go(i)}
 className={cn(
 "rounded-full transition-all",
 on ? "h-2 w-6 bg-[#1d1d1f]" : "h-2 w-2 bg-[#86868b] hover:bg-[#6e6e73]"
 )}
 />
 );
 })}
 </div>

 <button
 type="button"
 aria-label={playing ? "Pause carousel" : "Play carousel"}
 onClick={() => setPlaying((p) => !p)}
 className="inline-flex h-9 w-9 items-center justify-center rounded-full bg-[#e8e8ed] text-[#1d1d1f] transition hover:bg-[#d2d2d7]"
 >
 {playing ? <Pause className="h-3.5 w-3.5" /> : <Play className="h-3.5 w-3.5 pl-0.5" />}
 </button>
 </div>
 </section>
 );
}

export default AppleCarousel;
