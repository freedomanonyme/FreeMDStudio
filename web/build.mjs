// Bundles src/*.js into ../Resources/web and copies KaTeX and Mermaid assets.
import { build } from "esbuild";
import { cpSync, mkdirSync, rmSync } from "node:fs";
const out = "../Resources/web";
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
for (const name of ["render", "editor"]) {
  await build({ entryPoints: [`src/${name}.js`], bundle: true, minify: true, format: "iife",
                target: "safari16", outfile: `${out}/${name}.js`, legalComments: "eof" });
}
cpSync("node_modules/mermaid/dist/mermaid.min.js", `${out}/mermaid.min.js`);
cpSync("node_modules/katex/dist/katex.min.css", `${out}/katex/katex.min.css`);
cpSync("node_modules/katex/dist/fonts", `${out}/katex/fonts`, { recursive: true });
console.log("web assets built");
