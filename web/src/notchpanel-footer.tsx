import { FluidType } from "@/components/ui/fluid-type";

export function NotchPanelFluidFooter() {
  return (
    <section className="relative w-full bg-black text-white" aria-label="NotchPanel footer brand">
      <style>{`
        @import url('https://fonts.googleapis.com/css2?family=Host+Grotesk:wght@300..800&display=swap');
        .np-fluid-type { font-family: 'Host Grotesk', ui-sans-serif, system-ui, sans-serif; }
      `}</style>
      <div className="np-fluid-type relative h-[min(52vh,420px)] w-full overflow-hidden">
        <FluidType
          lines={["NotchPanel"]}
          colors={["#2563c6", "#30b4cc", "#e85d04", "#f4a261"]}
          aberration={48}
          spill={0.14}
          linger={1}
          swirl={1}
          outline="rgba(255,255,255,0.22)"
          className="font-bold tracking-[-0.04em]"
        />
        <p className="pointer-events-none absolute inset-x-0 bottom-6 text-center text-[13px] text-white/45 sm:bottom-8 sm:text-[14px]">
          Move through the letters.
        </p>
      </div>
    </section>
  );
}
