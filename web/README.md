# NotchPanel marketing UI (React islands)

The main site under `../site` is static HTML. This package builds **shadcn-style** React islands for:

- `src/components/ui/skyline-freelance-hero.tsx` — Skyline SaaS hero
- `src/components/ui/fluid-type.tsx` — WebGL fluid-type footer wordmark

## Stack

- Vite + React 19 + TypeScript
- Tailwind CSS v4 (`@tailwindcss/vite`)
- `framer-motion`, `lucide-react`
- Components live in `/components/ui` (via `@/components/ui`) — the shadcn default so CLI adds stay consistent

## Commands

```bash
cd web
npm install
npm run build   # writes ../site/react + injects tags into ../site/index.html
```

Then deploy from the repo root:

```bash
npx wrangler deploy
```

## Dev

```bash
npm run dev
```

Open the Vite preview of `site-entry.html`, or serve `../site` after a build.
