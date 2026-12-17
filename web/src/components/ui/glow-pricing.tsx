"use client";

import React, { useState } from "react";
import { ArrowUpRight, Check, Sparkles } from "lucide-react";
import { motion, AnimatePresence } from "framer-motion";

function cn(...classes: Array<string | false | null | undefined>): string {
  return classes.filter(Boolean).join(" ");
}

/** NotchPanel brand tokens */
const NP = {
  bg: "#f7f9fc",
  ink: "#141820",
  muted: "#8b93a3",
  ink2: "#4a5160",
  line: "#e4e9f1",
  accent: "#2563c6",
  accentHover: "#1d4f9f",
  warm: "#f3f6fb",
  panel: "#eef2f8",
};

export type GlowBilling = "monthly" | "yearly";

export interface GlowPlan {
  id: string;
  audience: string;
  name: string;
  description: string;
  monthlyPrice: string;
  yearlyPrice: string;
  monthlyNote: string;
  yearlyNote: string;
  ctaLabel: string;
  ctaHref?: string;
  ctaOnClick?: () => void;
  finePrint: string;
  features: string[];
  featured?: boolean;
  badge?: string;
}

export interface GlowPricingProps {
  eyebrow?: string;
  titleLine1?: string;
  titleLine2?: string;
  lead?: string;
  monthlyLabel?: string;
  yearlyLabel?: string;
  saveText?: string;
  showBillingToggle?: boolean;
  plans: GlowPlan[];
  finePrint?: string;
  className?: string;
}

function Price({
  value,
  suffix,
}: {
  value: string;
  suffix?: string;
}) {
  const isCustom =
    !value.startsWith("$") && value.toLowerCase() !== "free" && !/^\d/.test(value);
  return (
    <div className="flex items-end gap-1.5">
      <span
        className={cn(
          "font-semibold tracking-[-0.05em] text-[clamp(40px,5vw,52px)] leading-none",
          isCustom ? "tracking-[-0.04em]" : null
        )}
      >
        {value}
      </span>
      {suffix ? (
        <span className="mb-1.5 text-[14px] font-medium text-current/55">{suffix}</span>
      ) : null}
    </div>
  );
}

function PlanCard({
  plan,
  billing,
}: {
  plan: GlowPlan;
  billing: GlowBilling;
}) {
  const price = billing === "yearly" ? plan.yearlyPrice : plan.monthlyPrice;
  const note = billing === "yearly" ? plan.yearlyNote : plan.monthlyNote;
  const featured = Boolean(plan.featured);

  const ctaClass = featured
    ? "bg-[#2563c6] text-white hover:bg-[#1d4f9f]"
    : "bg-[#141820] text-white hover:bg-[#1f2633]";

  const arrowWrap = featured
    ? "bg-white text-[#2563c6]"
    : "bg-[#2563c6] text-white";

  const CtaTag = plan.ctaHref ? "a" : "button";

  return (
    <motion.article
      layout
      className={cn(
        "relative flex h-full flex-col overflow-hidden rounded-[28px] border",
        featured
          ? "border-transparent bg-[#141820] text-white shadow-[0_30px_80px_rgba(37,99,198,0.22),0_0_0_1px_rgba(37,99,198,0.35),0_0_60px_rgba(37,99,198,0.18)]"
          : "border-[#e4e9f1] bg-white text-[#141820]"
      )}
    >
      {featured ? (
        <div
          aria-hidden="true"
          className="pointer-events-none absolute -left-16 -top-20 h-56 w-56 rounded-full bg-[#2563c6]/35 blur-3xl"
        />
      ) : null}

      <div
        className={cn(
          "relative flex flex-col gap-5 px-6 pb-6 pt-7 sm:px-7",
          featured
            ? "bg-gradient-to-br from-[#1a2744] via-[#141820] to-[#141820]"
            : "bg-[#f3f6fb]"
        )}
      >
        <div className="flex items-start justify-between gap-3">
          <div>
            <p
              className={cn(
                "text-[12px] font-semibold uppercase tracking-[0.08em]",
                featured ? "text-[#7eb0ff]" : "text-[#2563c6]"
              )}
            >
              {plan.audience}
            </p>
            <h3 className="mt-1 text-[22px] font-semibold tracking-[-0.03em]">{plan.name}</h3>
          </div>
          {plan.badge ? (
            <span
              className={cn(
                "inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[11px] font-semibold",
                featured ? "bg-[#2563c6] text-white" : "bg-[#141820] text-white"
              )}
            >
              <Sparkles className="h-3 w-3" aria-hidden="true" />
              {plan.badge}
            </span>
          ) : null}
        </div>

        <AnimatePresence mode="wait" initial={false}>
          <motion.div
            key={`${plan.id}-${billing}-${price}`}
            initial={{ opacity: 0, y: 6 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -6 }}
            transition={{ duration: 0.2 }}
          >
            <Price
              value={price}
              suffix={
                price.startsWith("$") && !note.toLowerCase().includes("once")
                  ? billing === "yearly"
                    ? "/year"
                    : "/month"
                  : undefined
              }
            />
            <p
              className={cn(
                "mt-2 text-[13px]",
                featured ? "text-white/55" : "text-[#8b93a3]"
              )}
            >
              {note}
            </p>
          </motion.div>
        </AnimatePresence>

        <p
          className={cn(
            "text-[14px] leading-relaxed",
            featured ? "text-white/70" : "text-[#4a5160]"
          )}
        >
          {plan.description}
        </p>

        <CtaTag
          {...(plan.ctaHref
            ? { href: plan.ctaHref }
            : { type: "button" as const, onClick: plan.ctaOnClick })}
          className={cn(
            "group relative mt-1 inline-flex w-full items-center justify-between gap-3 rounded-full px-5 py-3.5 text-[14px] font-semibold tracking-[-0.01em] transition",
            ctaClass
          )}
        >
          <span>{plan.ctaLabel}</span>
          <span
            className={cn(
              "inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-full transition group-hover:rotate-45",
              arrowWrap
            )}
          >
            <ArrowUpRight className="h-4 w-4" aria-hidden="true" />
          </span>
        </CtaTag>

        <p
          className={cn(
            "text-center text-[12px]",
            featured ? "text-white/45" : "text-[#8b93a3]"
          )}
        >
          {plan.finePrint}
        </p>
      </div>

      <div className="relative flex flex-1 flex-col gap-3 px-6 py-6 sm:px-7">
        <p
          className={cn(
            "text-[12px] font-semibold uppercase tracking-[0.06em]",
            featured ? "text-white/50" : "text-[#8b93a3]"
          )}
        >
          What’s included
        </p>
        <ul className="flex flex-col gap-2.5">
          {plan.features.map((feature) => (
            <li key={feature} className="flex items-start gap-2.5 text-[14px] leading-snug">
              <span
                className={cn(
                  "mt-0.5 inline-flex h-5 w-5 shrink-0 items-center justify-center rounded-full",
                  featured ? "bg-[#2563c6] text-white" : "bg-[#141820] text-white"
                )}
              >
                <Check className="h-3 w-3" strokeWidth={3} aria-hidden="true" />
              </span>
              <span className={featured ? "text-white/85" : "text-[#141820]"}>{feature}</span>
            </li>
          ))}
        </ul>
      </div>
    </motion.article>
  );
}

export function GlowPricing({
  eyebrow = "Pricing",
  titleLine1 = "Simple pricing that",
  titleLine2 = "grows with you.",
  lead = "Start free, upgrade when you’re ready.",
  monthlyLabel = "Monthly",
  yearlyLabel = "Yearly",
  saveText = "Save 20%",
  showBillingToggle = true,
  plans,
  finePrint,
  className,
}: GlowPricingProps) {
  const [billing, setBilling] = useState<GlowBilling>("monthly");

  return (
    <section
      className={cn(
        "relative w-full overflow-hidden px-4 py-16 sm:px-6 sm:py-20 md:py-24",
        className
      )}
      style={{ background: NP.bg, color: NP.ink }}
    >
      <div className="mx-auto max-w-[1120px]">
        <div className="mx-auto max-w-[640px] text-center">
          <p
            className="text-[12px] font-semibold uppercase tracking-[0.14em]"
            style={{ color: NP.accent }}
          >
            {eyebrow}
          </p>
          <h2 className="mt-3 text-balance text-[34px] font-bold leading-[1.05] tracking-[-0.04em] sm:text-[44px] md:text-[52px]">
            {titleLine1}{" "}
            <span style={{ color: NP.ink }}>{titleLine2}</span>
          </h2>
          <p
            className="mx-auto mt-4 max-w-[48ch] text-[15px] leading-relaxed sm:text-[16px]"
            style={{ color: NP.ink2 }}
          >
            {lead}
          </p>
        </div>

        {showBillingToggle ? (
          <div className="mt-8 flex flex-wrap items-center justify-center gap-3">
            <div
              role="tablist"
              aria-label="Billing period"
              className="inline-flex rounded-full border bg-white p-1 shadow-[0_8px_24px_rgba(20,24,32,0.06)]"
              style={{ borderColor: NP.line }}
            >
              {(
                [
                  ["monthly", monthlyLabel],
                  ["yearly", yearlyLabel],
                ] as const
              ).map(([id, label]) => {
                const active = billing === id;
                return (
                  <button
                    key={id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    onClick={() => setBilling(id)}
                    className={cn(
                      "relative rounded-full px-4 py-2 text-[13px] font-semibold transition",
                      active ? "text-white" : "hover:text-[#141820]"
                    )}
                    style={active ? undefined : { color: NP.ink2 }}
                  >
                    {active ? (
                      <motion.span
                        layoutId="glow-billing-pill"
                        className="absolute inset-0 rounded-full"
                        style={{ background: NP.accent }}
                        transition={{ type: "spring", stiffness: 380, damping: 32 }}
                      />
                    ) : null}
                    <span className="relative z-10">{label}</span>
                  </button>
                );
              })}
            </div>
            {saveText ? (
              <span
                className="inline-flex items-center rounded-full px-3 py-1 text-[12px] font-semibold text-white"
                style={{ background: NP.accent }}
              >
                {saveText}
              </span>
            ) : null}
          </div>
        ) : saveText ? (
          <div className="mt-8 flex justify-center">
            <span
              className="inline-flex items-center rounded-full px-3 py-1 text-[12px] font-semibold text-white"
              style={{ background: NP.accent }}
            >
              {saveText}
            </span>
          </div>
        ) : null}

        <div className="mt-10 grid grid-cols-1 gap-5 lg:mt-12 lg:grid-cols-3 lg:items-stretch lg:gap-6">
          {plans.map((plan) => (
            <PlanCard key={plan.id} plan={plan} billing={billing} />
          ))}
        </div>

        {finePrint ? (
          <p
            className="mx-auto mt-10 max-w-[52ch] text-center text-[13px] leading-relaxed"
            style={{ color: NP.muted }}
          >
            {finePrint}
          </p>
        ) : null}
      </div>
    </section>
  );
}

export default GlowPricing;
