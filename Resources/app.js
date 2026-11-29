// Page logic for FreeMDStudio: rendering, modes, editor, table of contents, find, tasks.
"use strict";
const post = (name, value) => window.webkit.messageHandlers[name].postMessage(value);
const $ = (id) => document.getElementById(id);
const preview = $("preview"), doc = $("doc"), side = $("side");
let strings = { find: "Find", none: "No results", of: "of", copy: "Copy", copied: "Copied", words: "words", min: "min read" };
let source = "", mode = "read", editorReady = false, lineNumbers = false;
let blockStarts = [];   // source line of each rendered top-level block, for scroll sync

// ---- Settings from the app ----
function setStrings(s) {
  strings = Object.assign(strings, s);
  $("findInput").placeholder = strings.find;
  document.querySelectorAll("#formatBar button").forEach((b) => { if (strings.fmt && strings.fmt[b.dataset.cmd]) b.title = strings.fmt[b.dataset.cmd]; });
}
document.querySelectorAll("#formatBar button").forEach((b) => {
  b.addEventListener("mousedown", (e) => e.preventDefault());   // keep the editor's selection
  b.addEventListener("click", () => FMVEditor.format(b.dataset.cmd));
});
// Pressed buttons (and menu checkmarks) for the formats at the cursor.
let lastFormats = "";
function showFormats(list) {
  document.querySelectorAll("#formatBar button").forEach((b) => b.classList.toggle("on", list.includes(b.dataset.cmd)));
  const key = list.slice().sort().join(",");
  if (key !== lastFormats) { lastFormats = key; post("formats", list); }
}
function format(cmd) { if (mode !== "read") FMVEditor.format(cmd); }
function setSidebar(show) { document.body.classList.toggle("noside", !show); }
function setTheme(name) {
  if (name === "auto") document.documentElement.removeAttribute("data-theme");
  else document.documentElement.setAttribute("data-theme", name);
}
function setWidth(name) { document.documentElement.setAttribute("data-width", name); }
function setLineNumbers(on) { lineNumbers = on; if (editorReady) FMVEditor.setLineNumbers(on); }
function setMode(m) {
  mode = m;
  document.body.className = document.body.className.replace(/mode-\w+/, "mode-" + m);
  if (m !== "read") {
    ensureEditor();
    FMVEditor.setLivePreview(m === "edit");   // Edit: write in the formatted text; Side by Side: raw Markdown
    FMVEditor.focus();
  }
}

// ---- Loading and rendering ----
function load(md, baseHref, keepScroll) {
  $("base").href = baseHref;
  source = md;
  if (editorReady) FMVEditor.set(md);
  renderPreview(keepScroll);
}

// YAML front matter: a first "---" block whose lines look like "key: value" (so a rule at the top is not hidden).
function stripFrontMatter(md) {
  if (!md.startsWith("---\n")) return md;
  const end = md.indexOf("\n---", 4);
  if (end < 0) return md;
  const block = md.slice(4, end).split("\n").filter((l) => l.trim());
  if (!block.length || !/^[\w.-]+\s*:/.test(block[0])) return md;
  const after = md.indexOf("\n", end + 4);
  return after < 0 ? "" : md.slice(after + 1);
}

function wikiLinks(md) {
  const parts = md.split(/(```[\s\S]*?```|`[^`\n]*`)/g);
  return parts.map((p, i) => i % 2 ? p : p.replace(/\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/g,
    (_, target, label) => `<a class="wiki" href="wiki:${encodeURIComponent(target.trim())}">${(label || target).trim()}</a>`)
  ).join("");
}

function slug(text, used) {
  let s = text.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
    .replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "section";
  let base = s, i = 2;
  while (used.has(s)) s = base + "-" + i++;
  used.add(s);
  return s;
}

function renderPreview(keepScroll) {
  const y = keepScroll ? preview.scrollTop : 0;
  const body = stripFrontMatter(source);
  const offset = source.slice(0, source.length - body.length).split("\n").length - 1;
  doc.innerHTML = FMVRender.toHTML(wikiLinks(body));
  blockStarts = FMVRender.blockLines(body).map((n) => n + offset);
  // Task boxes sit directly in the <li>, or inside its first <p> when the list has blank lines between items.
  doc.querySelectorAll('li > input[type="checkbox"], li > p:first-child > input[type="checkbox"]:first-child').forEach((box, i) => {
    box.disabled = false;
    const li = box.closest("li");
    li.classList.add("task");
    if (box.checked) li.classList.add("done");
    box.addEventListener("change", () => toggleTask(i));
  });
  const used = new Set();
  side.innerHTML = "";
  const lines = headingLines();
  doc.querySelectorAll("h1, h2, h3").forEach((h, i) => {
    h.id = slug(h.textContent, used);
    const a = document.createElement("a");
    a.textContent = h.textContent;
    a.href = "#" + h.id;
    a.className = "l" + h.tagName[1];
    a.dataset.target = h.id;
    if (lines[i]) a.dataset.line = lines[i];
    side.appendChild(a);
  });
  preview.scrollTop = y;
  FMVRender.decorate(doc, strings.copy, strings.copied).then(syncPreview);   // diagrams change heights
  if ($("find").classList.contains("open") && $("findInput").value) search($("findInput").value, false);
  updateStats();
  spy();
}

// Source line numbers of level 1–3 headings, in document order (front matter and code excluded).
function headingLines() {
  const all = source.split("\n"), out = [];
  let i = 0, fence = false;
  if (all[0] === "---") { i = all.indexOf("---", 1) + 1 || 0; }
  for (; i < all.length; i++) {
    const t = all[i].trim();
    if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue; }
    if (!fence && /^#{1,3}\s/.test(t)) out.push(i + 1);
  }
  return out;
}

function updateStats() {
  const words = (stripFrontMatter(source).match(/[\p{L}\p{N}'’-]+/gu) || []).length;
  $("stats").textContent = `${words.toLocaleString()} ${strings.words} · ${Math.max(1, Math.round(words / 230))} ${strings.min}`;
}

// ---- Editing ----
let renderTimer;
function ensureEditor() {
  if (editorReady) return;
  FMVEditor.create($("editorHost"), source, (text) => {
    source = text;
    post("edited", text);
    clearTimeout(renderTimer);
    renderTimer = setTimeout(() => { renderPreview(true); syncPreview(); }, 180);
  }, lineNumbers, (data, ext, pos) => post("saveImage", { data, ext, pos }), showFormats, highlightSectionAt);
  FMVEditor.onScroll(syncPreview);
  editorReady = true;
}

// Side by side: keep the preview on the block the editor shows at its top.
function syncPreview() {
  if (mode !== "split" || !editorReady) return;
  const blocks = [...doc.children].filter((el) => !el.classList.contains("footnotes"));
  if (!blocks.length || blocks.length < blockStarts.length) {
    const r = FMVEditor.scrollRatio();
    preview.scrollTop = r * (preview.scrollHeight - preview.clientHeight);
    return;
  }
  const t = FMVEditor.topLine();
  let i = 0;
  while (i + 1 < blockStarts.length && blockStarts[i + 1] <= t) i++;
  const top = (el) => el.getBoundingClientRect().top - preview.getBoundingClientRect().top + preview.scrollTop;
  const start = blockStarts[i], end = blockStarts[i + 1] ?? (start + 1);
  const y0 = top(blocks[i]), y1 = blocks[i + 1] ? top(blocks[i + 1]) : y0 + blocks[i].offsetHeight;
  const frac = Math.max(0, Math.min(1, (t - start) / Math.max(1, end - start)));
  preview.scrollTop = y0 + frac * (y1 - y0) - 24;
}

// A task checkbox flips "[ ]" ↔ "[x]" on the n-th task line (code blocks excluded).
function toggleTask(index) {
  const lines = source.split("\n");
  const re = /^((?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+)\[([ xX])\]/;
  let count = 0, fence = false;
  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue; }
    if (fence) continue;
    const m = lines[i].match(re);
    if (!m) continue;
    if (count++ === index) {
      lines[i] = lines[i].replace(re, (_, p, x) => p + (x === " " ? "[x]" : "[ ]"));
      source = lines.join("\n");
      if (editorReady) FMVEditor.set(source);
      post("edited", source);
      renderPreview(true);
      return;
    }
  }
}

// ---- Table of contents highlight ----
// While editing, the highlighted entry is the section that contains the cursor.
function highlightSectionAt(line) {
  if (mode === "read") return;
  const links = [...side.querySelectorAll("a")];
  let current = null;
  for (const a of links) if (a.dataset.line && Number(a.dataset.line) <= line) current = a;
  links.forEach((a) => a.classList.toggle("active", a === current));
  if (current) current.scrollIntoView({ block: "nearest" });
}
function spy() {
  if (mode !== "read") return;
  const links = [...side.querySelectorAll("a")];
  let current = null;
  const top = preview.getBoundingClientRect().top;
  for (const a of links) {
    const h = document.getElementById(a.dataset.target);
    if (h && h.getBoundingClientRect().top - top < 120) current = a;
  }
  links.forEach((a) => a.classList.toggle("active", a === current));
}
preview.addEventListener("scroll", spy, { passive: true });

document.addEventListener("click", (e) => {
  const a = e.target.closest("a");
  if (!a || a.closest("#find")) return;
  const href = a.getAttribute("href") || "";
  if (!href) return;
  e.preventDefault();
  if (href.startsWith("#")) {
    if (a.dataset.line && mode !== "read") FMVEditor.scrollToLine(Number(a.dataset.line));
    const el = document.getElementById(decodeURIComponent(href.slice(1)));
    if (el && mode !== "edit") el.scrollIntoView({ behavior: "smooth", block: "start" });
    return;
  }
  post("link", href);
});

// Double-click in the preview: edit that spot (Read switches to Edit; Side by Side moves the cursor).
doc.addEventListener("dblclick", (e) => {
  if (e.target.closest("a, input, .copy")) return;
  const blocks = [...doc.children].filter((el) => !el.classList.contains("footnotes"));
  const block = e.target.closest("#doc > *");
  const i = blocks.indexOf(block);
  if (i < 0 || !blockStarts[i]) return;
  if (mode === "read") post("editAt", blockStarts[i]);
  else { FMVEditor.scrollToLine(blockStarts[i]); }
});
function editAt(line) { ensureEditor(); FMVEditor.scrollToLine(line); }

// ---- Find (reading view); the editor has its own search panel ----
const findBar = $("find"), findInput = $("findInput"), findCount = $("findCount");
let hits = [], current = -1;
function clearHits() {
  doc.querySelectorAll("mark.hit").forEach((m) => m.replaceWith(document.createTextNode(m.textContent)));
  doc.normalize();
  hits = []; current = -1;
}
function fold(s) { return s.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }
function search(term, jump = true) {
  clearHits();
  if (!term) { findCount.textContent = ""; return; }
  const needle = fold(term);
  const walker = document.createTreeWalker(doc, NodeFilter.SHOW_TEXT, {
    acceptNode: (n) => n.parentElement.closest(".katex, .mermaid-block, svg") ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT,
  });
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  for (const node of nodes) {
    const text = node.nodeValue;
    let hay = fold(text);
    if (hay.length !== text.length) hay = text.toLowerCase();
    let idx = hay.indexOf(needle), last = 0;
    if (idx < 0) continue;
    const frag = document.createDocumentFragment();
    while (idx >= 0) {
      frag.appendChild(document.createTextNode(text.slice(last, idx)));
      const m = document.createElement("mark");
      m.className = "hit";
      m.textContent = text.slice(idx, idx + needle.length);
      frag.appendChild(m);
      hits.push(m);
      last = idx + needle.length;
      idx = hay.indexOf(needle, last);
    }
    frag.appendChild(document.createTextNode(text.slice(last)));
    node.replaceWith(frag);
  }
  if (hits.length) { current = 0; if (jump) focusHit(); else { hits[0].classList.add("current"); updateCount(); } }
  else findCount.textContent = strings.none;
}
function updateCount() { findCount.textContent = hits.length ? `${current + 1} ${strings.of} ${hits.length}` : strings.none; }
function focusHit() {
  hits.forEach((h, i) => h.classList.toggle("current", i === current));
  if (hits[current]) hits[current].scrollIntoView({ block: "center", behavior: "smooth" });
  updateCount();
}
function findNext(dir) {
  if (mode !== "read") { FMVEditor.openSearch(); return; }
  if (!findBar.classList.contains("open")) { openFind(); return; }
  if (!hits.length) return;
  current = (current + dir + hits.length) % hits.length;
  focusHit();
}
function openFind(term) {
  if (mode !== "read") { FMVEditor.openSearch(); return; }
  findBar.classList.add("open");
  const sel = String(window.getSelection() || "").trim();
  if (term) findInput.value = term;
  else if (sel && sel.length < 80 && !sel.includes("\n")) findInput.value = sel;
  findInput.focus(); findInput.select();
  if (findInput.value) search(findInput.value);
}
function closeFind() { findBar.classList.remove("open"); clearHits(); findCount.textContent = ""; }
let debounce;
findInput.addEventListener("input", () => { clearTimeout(debounce); debounce = setTimeout(() => search(findInput.value), 120); });
findInput.addEventListener("keydown", (e) => {
  if (e.key === "Enter") { e.preventDefault(); findNext(e.shiftKey ? -1 : 1); }
  if (e.key === "Escape") { e.preventDefault(); closeFind(); }
});
$("findNext").onclick = () => findNext(1);
$("findPrev").onclick = () => findNext(-1);
$("findClose").onclick = closeFind;

// ---- Export ----
function exportHTML(title) {
  const css = $("style").textContent;
  const theme = document.documentElement.getAttribute("data-theme");
  return `<!doctype html><html${theme ? ` data-theme="${theme}"` : ""}><head><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width, initial-scale=1"><title>${title.replace(/</g, "&lt;")}</title>` +
    `<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.css">` +
    `<style>${css} html,body{overflow:auto;height:auto} #preview{padding:48px 24px 80px}</style></head>` +
    `<body><main id="preview"><article>${doc.innerHTML.replace(/<mark class="hit[^"]*">([^<]*)<\/mark>/g, "$1")}</article></main></body></html>`;
}
