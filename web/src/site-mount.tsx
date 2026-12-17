import { StrictMode, type ReactNode } from "react";
import { createRoot } from "react-dom/client";
import "./index.css";
import { NotchPanelPinfoldHome } from "./notchpanel-pinfold";
import { NotchPanelFluidFooter } from "./notchpanel-footer";

function mount(id: string, node: ReactNode) {
  const el = document.getElementById(id);
  if (!el) return;
  createRoot(el).render(<StrictMode>{node}</StrictMode>);
}

mount("np-pinfold-home", <NotchPanelPinfoldHome />);
mount("np-fluid-footer", <NotchPanelFluidFooter />);
