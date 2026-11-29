// Markdown → HTML for FreeMDStudio: GFM, footnotes, GitHub alerts, KaTeX math,
// highlighted code, copy buttons, Mermaid diagrams (loaded only when a document has one).
import { Marked } from "marked";
import markedFootnote from "marked-footnote";
import markedAlert from "marked-alert";
import markedKatex from "marked-katex-extension";
import hljs from "highlight.js/lib/common";

const marked = new Marked({ gfm: true, breaks: false });
const plainLexer = new Marked({ gfm: true, breaks: false });
marked.use(markedFootnote());
marked.use(markedAlert());
marked.use(markedKatex({ throwOnError: false, nonStandard: true }));
marked.use({
  renderer: {
    code({ text, lang }) {
      const language = (lang || "").trim().split(/\s+/)[0].toLowerCase();
      if (language === "mermaid") {
        return `<div class="mermaid-block"><pre class="mermaid">${escapeHtml(text)}</pre></div>`;
      }
      let html;
      if (language && hljs.getLanguage(language)) {
        html = hljs.highlight(text, { language, ignoreIllegals: true }).value;
      } else {
        html = escapeHtml(text);
      }
      const label = language ? `<span class="code-lang">${escapeHtml(language)}</span>` : "";
      return `<div class="code-block">${label}<button class="copy" type="button"></button><pre><code class="hljs">${html}</code></pre></div>`;
    },
  },
});

function escapeHtml(s) {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

// Resolve assets next to this script, not relative to the document's <base>.
const assetBase = document.currentScript ? document.currentScript.src.replace(/[^/]*$/, "") : "web/";
let mermaidLoading = null;
function loadMermaid() {
  if (window.mermaid) return Promise.resolve(window.mermaid);
  if (!mermaidLoading) {
    mermaidLoading = new Promise((resolve, reject) => {
      const s = document.createElement("script");
      s.src = assetBase + "mermaid.min.js";
      s.onload = () => resolve(window.mermaid);
      s.onerror = reject;
      document.head.appendChild(s);
    });
  }
  return mermaidLoading;
}

function isDark() {
  const t = document.documentElement.getAttribute("data-theme");
  if (t === "dark") return true;
  if (t === "light" || t === "sepia") return false;
  return window.matchMedia("(prefers-color-scheme: dark)").matches;
}

async function renderMermaid(root) {
  const blocks = root.querySelectorAll("pre.mermaid");
  if (!blocks.length) return;
  const mermaid = await loadMermaid();
  mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: isDark() ? "dark" : "default" });
  try { await mermaid.run({ nodes: blocks, suppressErrors: true }); } catch (e) { /* bad diagram: leave source visible */ }
}

window.FMVRender = {
  toHTML(md) { return marked.parse(md); },
  // 1-based start line of each top-level block that produces an element (blank lines excluded).
  blockLines(md) {
    // A plain lexer (no extensions): the footnote extension keeps state and must not lex twice.
    // Footnote definitions ("[^1]: …") render at the end, so they are skipped here.
    const out = [];
    let line = 1;
    for (const tok of plainLexer.lexer(md)) {
      const isFootnoteDef = /^\[\^[^\]]+\]:/.test(tok.raw.trimStart());
      if (!["space", "def"].includes(tok.type) && !isFootnoteDef) out.push(line);
      line += (tok.raw.match(/\n/g) || []).length;
    }
    return out;
  },
  async decorate(root, copyLabel, copiedLabel) {
    root.querySelectorAll(".code-block button.copy").forEach((b) => {
      b.textContent = copyLabel;
      b.onclick = () => {
        const code = b.parentElement.querySelector("code").innerText;
        navigator.clipboard.writeText(code).then(() => {
          b.textContent = copiedLabel;
          setTimeout(() => (b.textContent = copyLabel), 1200);
        });
      };
    });
    await renderMermaid(root);
  },
};
