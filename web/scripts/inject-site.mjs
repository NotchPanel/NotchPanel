import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const manifestPath = resolve(root, "../site/react/.vite/manifest.json");
const indexPath = resolve(root, "../site/index.html");

if (!existsSync(manifestPath)) {
  console.error("Missing build manifest at", manifestPath);
  process.exit(1);
}

const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const entry =
  manifest["site-entry.html"] ||
  Object.values(manifest).find((e) => e.isEntry);

if (!entry) {
  console.error("No entry found in Vite manifest");
  process.exit(1);
}

const jsHref = `/react/${entry.file}`;
const cssHrefs = (entry.css || []).map((c) => `/react/${c}`);

let html = readFileSync(indexPath, "utf8");

// Strip previous inject block
html = html.replace(
  /\n?\s*<!-- np-react-inject -->[\s\S]*?<!-- \/np-react-inject -->\n?/g,
  "\n"
);

const inject = [
  "<!-- np-react-inject -->",
  ...cssHrefs.map(
    (href) =>
      `  <link rel="stylesheet" href="${href}" />`
  ),
  `  <script type="module" src="${jsHref}"></script>`,
  "  <!-- /np-react-inject -->",
].join("\n");

if (!html.includes("</head>")) {
  console.error("site/index.html missing </head>");
  process.exit(1);
}

html = html.replace("</head>", `${inject}\n</head>`);
writeFileSync(indexPath, html);
console.log("Injected React assets into site/index.html");
console.log(" JS:", jsHref);
for (const c of cssHrefs) console.log(" CSS:", c);
