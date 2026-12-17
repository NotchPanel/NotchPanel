"use client";

import React, { useEffect, useMemo, useState } from "react";
import {
  motion,
  useMotionValue,
  useReducedMotion,
  useSpring,
  useTransform,
  type MotionValue,
} from "framer-motion";

function cn(...classes: Array<string | false | null | undefined>): string {
  return classes.filter(Boolean).join(" ");
}

export interface CurvedLtrSlide {
  src: string;
  alt: string;
  label?: string;
  caption?: string;
}

export interface CurvedLtrGalleryProps {
  headline?: string;
  subcopy?: string;
  slides: CurvedLtrSlide[];
  /** Seconds for one full loop across a single slide set. */
  loopSeconds?: number;
  className?: string;
}

function SlideCard({
  slide,
  index,
  trackX,
  cardWidth,
  gap,
  reducedMotion,
}: {
  slide: CurvedLtrSlide;
  index: number;
  trackX: MotionValue<number>;
  cardWidth: number;
  gap: number;
  reducedMotion: boolean;
}) {
  const centerOffset = useTransform(trackX, (x) => {
    const left = x + index * (cardWidth + gap);
    const mid = left + cardWidth / 2;
    const vw = typeof window !== "undefined" ? window.innerWidth : 1200;
    return mid - vw / 2;
  });

  const rotateY = useTransform(centerOffset, [-520, 0, 520], [38, 0, -38]);
  const scale = useTransform(centerOffset, [-520, 0, 520], [0.86, 1, 0.86]);
  const opacity = useTransform(
    centerOffset,
    [-640, -180, 0, 180, 640],
    [0.28, 0.72, 1, 0.72, 0.28]
  );
  const filter = useTransform(
    centerOffset,
    [-520, 0, 520],
    ["brightness(0.55)", "brightness(1)", "brightness(0.55)"]
  );

  return (
    <motion.figure
      style={
        reducedMotion
          ? { width: cardWidth }
          : {
              width: cardWidth,
              rotateY,
              scale,
              opacity,
              filter,
            }
      }
      className="relative shrink-0 overflow-hidden rounded-[28px] bg-zinc-900 shadow-[0_24px_60px_rgba(0,0,0,0.45)]"
    >
      <div className="relative overflow-hidden rounded-[28px]" style={{ aspectRatio: "16 / 10" }}>
        <img
          src={slide.src}
          alt={slide.alt}
          loading="lazy"
          decoding="async"
          className="absolute inset-0 h-full w-full object-cover object-center"
        />
        <div className="pointer-events-none absolute inset-0 bg-gradient-to-t from-black/55 via-transparent to-black/10" />
        {(slide.label || slide.caption) && (
          <figcaption className="absolute inset-x-0 bottom-0 p-4 text-left sm:p-5">
            {slide.label ? (
              <p className="text-[13px] font-semibold tracking-[-0.02em] text-white sm:text-[14px]">
                {slide.label}
              </p>
            ) : null}
            {slide.caption ? (
              <p className="mt-0.5 text-[12px] leading-snug text-white/70 sm:text-[13px]">
                {slide.caption}
              </p>
            ) : null}
          </figcaption>
        )}
      </div>
    </motion.figure>
  );
}

export function CurvedLtrGallery({
  headline = "Every frame, brought into focus.",
  subcopy = "Images curve in from one edge, flatten out at the centre, then fade away round the other.",
  slides,
  loopSeconds = 28,
  className,
}: CurvedLtrGalleryProps) {
  const reducedMotion = Boolean(useReducedMotion());
  const [cardWidth, setCardWidth] = useState(420);
  const [paused, setPaused] = useState(false);
  const rawX = useMotionValue(0);
  const x = useSpring(rawX, { stiffness: 90, damping: 28, mass: 0.4 });
  const gap = 22;

  const loopSlides = useMemo(() => [...slides, ...slides, ...slides], [slides]);
  const setWidth = slides.length * (cardWidth + gap);

  useEffect(() => {
    const sync = () => {
      const w = typeof window !== "undefined" ? window.innerWidth : 1200;
      setCardWidth(w < 640 ? Math.min(300, w * 0.78) : w < 1024 ? 360 : 440);
    };
    sync();
    window.addEventListener("resize", sync, { passive: true });
    return () => window.removeEventListener("resize", sync);
  }, []);

  useEffect(() => {
    if (reducedMotion || paused || setWidth <= 0) return;
    let raf = 0;
    let last = performance.now();
    const pxPerMs = setWidth / (loopSeconds * 1000);

    const tick = (now: number) => {
      const dt = Math.min(48, now - last);
      last = now;
      let next = rawX.get() - pxPerMs * dt;
      if (next <= -setWidth) next += setWidth;
      rawX.set(next);
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [loopSeconds, paused, rawX, reducedMotion, setWidth]);

  return (
    <section
      aria-label={headline}
      className={cn(
        "relative w-full overflow-hidden bg-black py-16 text-white sm:py-20 md:py-24",
        className
      )}
      onMouseEnter={() => setPaused(true)}
      onMouseLeave={() => setPaused(false)}
      onFocusCapture={() => setPaused(true)}
      onBlurCapture={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget as Node | null)) {
          setPaused(false);
        }
      }}
    >
      <div className="relative z-10 mx-auto max-w-[780px] px-4 text-center sm:px-6">
        <h2 className="text-balance text-[32px] font-bold leading-[1.05] tracking-[-0.04em] sm:text-[44px] md:text-[52px]">
          {headline}
        </h2>
      </div>

      <div className="relative mt-10 sm:mt-14" style={{ perspective: "1400px" }}>
        <div
          aria-hidden="true"
          className="pointer-events-none absolute inset-y-0 left-0 z-20 w-16 bg-gradient-to-r from-black via-black/70 to-transparent sm:w-28"
        />
        <div
          aria-hidden="true"
          className="pointer-events-none absolute inset-y-0 right-0 z-20 w-16 bg-gradient-to-l from-black via-black/70 to-transparent sm:w-28"
        />

        <motion.div
          style={{
            x: reducedMotion ? 0 : x,
            transformStyle: "preserve-3d",
          }}
          className="flex items-center gap-[22px] px-[8vw] will-change-transform"
        >
          {loopSlides.map((slide, index) => (
            <SlideCard
              key={`${slide.src}-${index}`}
              slide={slide}
              index={index}
              trackX={x}
              cardWidth={cardWidth}
              gap={gap}
              reducedMotion={reducedMotion}
            />
          ))}
        </motion.div>
      </div>

      <p className="relative z-10 mx-auto mt-10 max-w-[42ch] px-4 text-center text-[13px] leading-relaxed text-white/55 sm:mt-12 sm:text-[14px]">
        {subcopy}
      </p>
    </section>
  );
}

export default CurvedLtrGallery;
