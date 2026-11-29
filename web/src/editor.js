// Source editor for FreeMDStudio, built on CodeMirror 6.
import { EditorView, keymap, lineNumbers, highlightActiveLine, drawSelection, Decoration, ViewPlugin, WidgetType } from "@codemirror/view";
import { EditorState, Compartment } from "@codemirror/state";
import { defaultKeymap, history, historyKeymap, indentWithTab } from "@codemirror/commands";
import { markdown, markdownLanguage } from "@codemirror/lang-markdown";
import { syntaxHighlighting, defaultHighlightStyle, HighlightStyle, syntaxTree } from "@codemirror/language";
import { search, searchKeymap, openSearchPanel, highlightSelectionMatches } from "@codemirror/search";
import { tags as t } from "@lezer/highlight";

const mdStyle = HighlightStyle.define([
  { tag: t.heading1, fontWeight: "700", fontSize: "1.6em" },
  { tag: t.heading2, fontWeight: "700", fontSize: "1.3em" },
  { tag: [t.heading3, t.heading4, t.heading5, t.heading6], fontWeight: "700" },
  { tag: t.strong, fontWeight: "700" },
  { tag: t.emphasis, fontStyle: "italic" },
  { tag: t.strikethrough, textDecoration: "line-through" },
  { tag: [t.link, t.url], color: "var(--link)" },
  { tag: [t.monospace], fontFamily: "ui-monospace, SF Mono, Menlo, monospace", color: "var(--code-fg)" },
  { tag: [t.processingInstruction, t.meta, t.contentSeparator], color: "var(--muted)", opacity: ".6", fontWeight: "400" },
  { tag: t.quote, color: "var(--muted)", fontStyle: "italic" },
]);

const theme = EditorView.theme({
  "&": { height: "100%", fontSize: "16.5px", backgroundColor: "var(--bg)", color: "var(--fg)" },
  ".cm-scroller": { fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif", lineHeight: "1.7" },
  ".cm-content": { padding: "28px 24px 40vh", maxWidth: "var(--width)", margin: "0 auto", caretColor: "var(--accent)" },
  ".cm-line": { padding: "0" },
  ".cm-rule": { background: "linear-gradient(var(--line), var(--line)) center / 100% 2px no-repeat", color: "transparent" },
  ".cm-plain-brackets, .cm-plain-brackets *": { color: "inherit !important", textDecoration: "none !important" },
  ".cm-task-box": { margin: "0 .5em 0 0", transform: "translateY(2px) scale(1.15)", accentColor: "var(--accent)", cursor: "pointer" },
  ".cm-task-done": { color: "var(--muted)" },
  ".cm-bullet": { color: "var(--muted)", padding: "0 .35em 0 .1em" },
  ".cm-quote-line": { borderLeft: "3px solid var(--line)", paddingLeft: "1em !important", color: "var(--muted)" },
  ".cm-rule span": { color: "transparent !important" },
  ".cm-rule.cm-activeLine span": { color: "var(--muted) !important" },
  ".cm-gutters": { backgroundColor: "var(--bg)", color: "var(--muted)", border: "none" },
  ".cm-activeLine": { backgroundColor: "var(--active-line)" },
  ".cm-selectionBackground, &.cm-focused .cm-selectionBackground, ::selection": { backgroundColor: "var(--selection) !important" },
  ".cm-cursor": { borderLeftColor: "var(--accent)" },
  ".cm-panels": { backgroundColor: "var(--side)", color: "var(--fg)" },
  ".cm-searchMatch": { backgroundColor: "var(--mark)" },
  ".cm-searchMatch-selected": { backgroundColor: "var(--mark-current)" },
});

let view = null;

// Draw horizontal rules ("---") as a real line in the editor, like in the preview.
const ruleLine = Decoration.line({ class: "cm-rule" });
function ruleDecorations(v) {
  const marks = [];
  for (const { from, to } of v.visibleRanges) {
    syntaxTree(v.state).iterate({ from, to, enter: (n) => {
      if (n.name === "HorizontalRule") marks.push(ruleLine.range(v.state.doc.lineAt(n.from).from));
    } });
  }
  return Decoration.set(marks, true);
}
const rules = ViewPlugin.fromClass(class {
  constructor(v) { this.decorations = ruleDecorations(v); }
  update(u) { if (u.docChanged || u.viewportChanged) this.decorations = ruleDecorations(u.view); }
}, { decorations: (p) => p.decorations });

class CheckboxWidget extends WidgetType {
  constructor(checked, from) { super(); this.checked = checked; this.from = from; }
  eq(o) { return o.checked === this.checked && o.from === this.from; }
  toDOM(v) {
    const box = document.createElement("input");
    box.type = "checkbox";
    box.checked = this.checked;
    box.className = "cm-task-box";
    box.addEventListener("mousedown", (e) => {
      e.preventDefault();
      v.dispatch({ changes: { from: this.from, to: this.from + 3, insert: this.checked ? "[ ]" : "[x]" } });
    });
    return box;
  }
  ignoreEvent() { return false; }
}
class BulletWidget extends WidgetType {
  eq() { return true; }
  toDOM() { const s = document.createElement("span"); s.className = "cm-bullet"; s.textContent = "•"; return s; }
}
const hide = Decoration.replace({});
const plainBrackets = Decoration.mark({ class: "cm-plain-brackets" });
const isRealLink = (node) => !!(node.getChild("URL") || node.getChild("LinkLabel"));
const quoteLine = Decoration.line({ class: "cm-quote-line" });
const taskDoneLine = Decoration.line({ class: "cm-task-done" });

function livePreviewDecorations(v) {
  const { state } = v;
  const active = new Set();
  for (const r of state.selection.ranges) {
    const a = state.doc.lineAt(r.from).number, b = state.doc.lineAt(r.to).number;
    for (let n = a; n <= b; n++) active.add(n);
  }
  const isActive = (pos) => active.has(state.doc.lineAt(pos).number);
  const marks = [];
  for (const { from, to } of v.visibleRanges) {
    syntaxTree(state).iterate({ from, to, enter: (n) => {
      const name = n.name;
      if (name === "Image" || name === "FencedCode" || name === "Table" || name === "HTMLBlock") return false;
      if (name === "Link" && !isRealLink(n.node)) { marks.push(plainBrackets.range(n.from, n.to)); return false; }
      if (isActive(n.from)) return;
      const after = state.sliceDoc(n.to, n.to + 1);
      switch (name) {
        case "HeaderMark":
          if (n.node.parent && n.node.parent.name.startsWith("ATXHeading")) marks.push(hide.range(n.from, after === " " ? n.to + 1 : n.to));
          break;
        case "EmphasisMark": case "StrikethroughMark": case "LinkMark":
          marks.push(hide.range(n.from, n.to)); break;
        case "CodeMark":
          if (n.node.parent && n.node.parent.name === "InlineCode") marks.push(hide.range(n.from, n.to));
          break;
        case "URL": case "LinkTitle":
          if (n.node.parent && n.node.parent.name === "Link") marks.push(hide.range(n.from, n.to));
          break;
        case "QuoteMark":
          marks.push(hide.range(n.from, after === " " ? n.to + 1 : n.to));
          marks.push(quoteLine.range(state.doc.lineAt(n.from).from));
          break;
        case "ListMark": {
          const item = n.node.parent;
          if (item && item.getChild("Task")) marks.push(hide.range(n.from, after === " " ? n.to + 1 : n.to));
          else if (item && item.parent && item.parent.name === "BulletList")
            marks.push(Decoration.replace({ widget: new BulletWidget() }).range(n.from, n.to));
          break;
        }
        case "TaskMarker": {
          const checked = /x/i.test(state.sliceDoc(n.from, n.to));
          marks.push(Decoration.replace({ widget: new CheckboxWidget(checked, n.from) }).range(n.from, n.to));
          if (checked) marks.push(taskDoneLine.range(state.doc.lineAt(n.from).from));
          break;
        }
      }
    } });
  }
  return Decoration.set(marks, true);
}
const livePreview = ViewPlugin.fromClass(class {
  constructor(v) { this.decorations = livePreviewDecorations(v); }
  update(u) { if (u.docChanged || u.viewportChanged || u.selectionSet) this.decorations = livePreviewDecorations(u.view); }
}, { decorations: (p) => p.decorations });
const live = new Compartment();

const gutter = new Compartment();
let hooks = { saveImage: null, onFormats: null, onCursor: null };

// Which formats apply at the cursor, from the Markdown syntax tree (shown as pressed buttons).
const NODE_FORMAT = {
  StrongEmphasis: "bold", Emphasis: "italic", Strikethrough: "strike", InlineCode: "code",
  ATXHeading1: "h1", SetextHeading1: "h1", ATXHeading2: "h2", SetextHeading2: "h2", ATXHeading3: "h3",
  OrderedList: "number", Task: "task", Blockquote: "quote", Link: "link", Image: "image",
  Table: "table", FencedCode: "codeblock",
};
function activeFormats(state) {
  const pos = state.selection.main.head;
  const found = new Set();
  for (const side of [-1, 1]) {
    for (let node = syntaxTree(state).resolveInner(pos, side); node; node = node.parent) {
      // "[Diapo 2]" with no address is plain text, not a link.
      if (NODE_FORMAT[node.name] && !(node.name === "Link" && !isRealLink(node))) found.add(NODE_FORMAT[node.name]);
      if (node.name === "BulletList") found.add("bullet");
      if (node.name === "ListItem" && node.getChild("Task")) found.add("task");
      if (node.name === "HorizontalRule") found.add("rule");
    }
  }
  // The cursor's line decides for line-level formats (a click at the start of "- [ ] x" is still a task).
  const line = state.doc.lineAt(pos);
  syntaxTree(state).iterate({ from: line.from, to: line.to, enter: (n) => {
    if (n.name === "Task") found.add("task");
    if (n.name === "HorizontalRule") found.add("rule");
  } });
  if (found.has("task")) found.delete("bullet");
  return [...found];
}

function isURL(s) { return /^(https?:\/\/|mailto:)[^\s]+$/i.test(s.trim()); }

function readImage(file) {
  return new Promise((resolve) => {
    const r = new FileReader();
    r.onload = () => resolve(String(r.result).split(",")[1]);
    r.readAsDataURL(file);
  });
}

async function handleImages(files, pos) {
  for (const f of files) {
    if (!f.type.startsWith("image/") || !hooks.saveImage) continue;
    const ext = (f.type.split("/")[1] || "png").replace("jpeg", "jpg").replace("svg+xml", "svg");
    hooks.saveImage(await readImage(f), ext, pos);
  }
}

// Paste a URL over selected text → link; paste or drop an image → saved next to the document.
const smartPaste = EditorView.domEventHandlers({
  paste(e, v) {
    const files = [...(e.clipboardData?.files || [])].filter((f) => f.type.startsWith("image/"));
    if (files.length) { e.preventDefault(); handleImages(files, v.state.selection.main.head); return true; }
    const text = e.clipboardData?.getData("text/plain") || "";
    const r = v.state.selection.main;
    if (!r.empty && isURL(text)) {
      e.preventDefault();
      const label = v.state.sliceDoc(r.from, r.to);
      v.dispatch({ changes: { from: r.from, to: r.to, insert: `[${label}](${text.trim()})` } });
      return true;
    }
    return false;
  },
  drop(e, v) {
    const files = [...(e.dataTransfer?.files || [])].filter((f) => f.type.startsWith("image/"));
    if (!files.length) return false;
    e.preventDefault();
    const pos = v.posAtCoords({ x: e.clientX, y: e.clientY }) ?? v.state.selection.main.head;
    handleImages(files, pos);
    return true;
  },
});

// ---- Formatting commands (used by the format bar and the Format menu) ----
function wrap(before, after, placeholder) {
  const { state } = view;
  const r = state.selection.main;
  const text = state.sliceDoc(r.from, r.to);
  const outer = state.sliceDoc(Math.max(0, r.from - before.length), Math.min(state.doc.length, r.to + after.length));
  if (text && outer === before + text + after) {          // already wrapped: unwrap
    view.dispatch({ changes: { from: r.from - before.length, to: r.to + after.length, insert: text },
                    selection: { anchor: r.from - before.length, head: r.to - before.length } });
    return;
  }
  const inner = text || placeholder;
  view.dispatch({ changes: { from: r.from, to: r.to, insert: before + inner + after },
                  selection: { anchor: r.from + before.length, head: r.from + before.length + inner.length } });
}

function selectedLines() {
  const { state } = view;
  const r = state.selection.main;
  const first = state.doc.lineAt(r.from).number, last = state.doc.lineAt(r.to).number;
  const lines = [];
  for (let n = first; n <= last; n++) lines.push(state.doc.line(n));
  return lines;
}

// Toggles a prefix on every selected line; `strip` removes any competing prefix first.
function prefixLines(make, strip, isOn) {
  const lines = selectedLines();
  const allOn = lines.every((l) => isOn(l.text));
  const changes = lines.map((l, i) => {
    const bare = l.text.replace(strip, "");
    return { from: l.from, to: l.to, insert: allOn ? bare : make(i) + bare };
  });
  view.dispatch({ changes });
}

const LIST = /^\s*(?:[-*+]\s+\[[ xX]\]\s+|[-*+]\s+|\d+[.)]\s+|>\s?)/;

function heading(level) {
  const marks = "#".repeat(level) + " ";
  prefixLines(() => marks, /^#{1,6}\s+/, (t) => t.startsWith(marks) && !t.startsWith(marks + "#"));
}

// Inserts a block (rule, table, code block) on its own, with one blank line around it,
// and leaves the cursor on the blank line after it — the same result wherever the cursor was.
function insertBlock(text, selectFrom, selectLen) {
  const { state } = view;
  const doc = state.doc;
  const line = doc.lineAt(state.selection.main.head);
  const prev = line.number > 1 ? doc.line(line.number - 1) : null;
  const next = line.number < doc.lines ? doc.line(line.number + 1) : null;
  const L = line.text;
  const prefix = L.trim() ? L + "\n\n" : (prev && prev.text.trim() ? "\n" : "");
  const suffix = next ? (next.text.trim() ? "\n" : "") : "\n";
  const insert = prefix + text + suffix;
  const blockStart = line.from + prefix.length;
  let cursor = line.from + insert.length + (next && !next.text.trim() ? 1 : 0);
  view.dispatch({
    changes: { from: line.from, to: line.to, insert },
    selection: selectLen != null && selectFrom != null
      ? { anchor: blockStart + selectFrom, head: blockStart + selectFrom + selectLen }
      : { anchor: Math.min(cursor, line.from + insert.length + (next ? 1 : 0)) },
    scrollIntoView: true,
  });
}

const commands = {
  bold: () => wrap("**", "**", "bold text"),
  italic: () => wrap("*", "*", "italic text"),
  strike: () => wrap("~~", "~~", "text"),
  code: () => wrap("`", "`", "code"),
  h1: () => heading(1), h2: () => heading(2), h3: () => heading(3),
  bullet: () => prefixLines(() => "- ", LIST, (t) => /^\s*[-*+]\s+(?!\[[ xX]\])/.test(t)),
  number: () => prefixLines((i) => `${i + 1}. `, LIST, (t) => /^\s*\d+[.)]\s+/.test(t)),
  task: () => prefixLines(() => "- [ ] ", LIST, (t) => /^\s*[-*+]\s+\[[ xX]\]\s+/.test(t)),
  quote: () => prefixLines(() => "> ", LIST, (t) => /^\s*>\s?/.test(t)),
  link: () => {
    const r = view.state.selection.main, text = view.state.sliceDoc(r.from, r.to) || "link text";
    const insert = `[${text}](https://)`;
    view.dispatch({ changes: { from: r.from, to: r.to, insert },
                    selection: { anchor: r.from + text.length + 3, head: r.from + insert.length - 1 } });
  },
  image: () => {
    const r = view.state.selection.main, alt = view.state.sliceDoc(r.from, r.to) || "description";
    const insert = `![${alt}](image.png)`;
    view.dispatch({ changes: { from: r.from, to: r.to, insert },
                    selection: { anchor: r.from + alt.length + 4, head: r.from + insert.length - 1 } });
  },
  codeblock: () => {
    const r = view.state.selection.main, text = view.state.sliceDoc(r.from, r.to);
    if (text) { view.dispatch({ changes: { from: r.from, to: r.to, insert: "```\n" + text + "\n```" } }); return; }
    insertBlock("```\n\n```", 4, 0);
  },
  table: () => insertBlock("| Column 1 | Column 2 | Column 3 |\n|---|---|---|\n| Text | Text | Text |\n| Text | Text | Text |", 2, 8),
  rule: () => insertBlock("---"),
  _test: () => null,
};
window.FMVEditor = {
  create(parent, doc, onChange, showLineNumbers = false, saveImage = null, onFormats = null, onCursor = null) {
    hooks.saveImage = saveImage;
    hooks.onFormats = onFormats;
    hooks.onCursor = onCursor;
    view = new EditorView({
      parent,
      state: EditorState.create({
        doc,
        extensions: [
          gutter.of(showLineNumbers ? lineNumbers() : []), live.of([]), history(), smartPaste, rules, drawSelection(), highlightActiveLine(), highlightSelectionMatches(),
          EditorView.lineWrapping, markdown({ base: markdownLanguage }), search({ top: true }),
          syntaxHighlighting(mdStyle), syntaxHighlighting(defaultHighlightStyle, { fallback: true }),
          keymap.of([...defaultKeymap, ...historyKeymap, ...searchKeymap, indentWithTab]),
          theme,
          EditorView.updateListener.of((u) => {
            if (u.docChanged) onChange(u.state.doc.toString());
            if ((u.docChanged || u.selectionSet) && hooks.onCursor) hooks.onCursor(u.state.doc.lineAt(u.state.selection.main.head).number);
            if ((u.docChanged || u.selectionSet) && hooks.onFormats) hooks.onFormats(activeFormats(u.state));
          }),
        ],
      }),
    });
    return view;
  },
  get() { return view ? view.state.doc.toString() : ""; },
  set(doc) {
    if (!view || doc === view.state.doc.toString()) return;
    const head = Math.min(view.state.selection.main.head, doc.length);
    view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: doc }, selection: { anchor: head } });
  },
  replaceLine(lineNumber, text) {
    const line = view.state.doc.line(lineNumber);
    view.dispatch({ changes: { from: line.from, to: line.to, insert: text } });
  },
  focus() { view && view.focus(); },
  cursorToLineEnd(n) {
    const line = view.state.doc.line(n);
    view.dispatch({ selection: { anchor: line.to } }); view.focus();
  },
  select(from, to) { view.dispatch({ selection: { anchor: from, head: to } }); view.focus(); },
  debugNodes(pos) {
    const out = [];
    for (let n = syntaxTree(view.state).resolveInner(pos, -1); n; n = n.parent) out.push(n.name);
    return out.join(" < ");
  },
  formatsAt(pos) { view.dispatch({ selection: { anchor: pos } }); return activeFormats(view.state); },
  setLivePreview(on) { view && view.dispatch({ effects: live.reconfigure(on ? livePreview : []) }); },
  setLineNumbers(on) { view && view.dispatch({ effects: gutter.reconfigure(on ? lineNumbers() : []) }); },
  insertAt(pos, text) {
    const at = Math.min(pos, view.state.doc.length);
    view.dispatch({ changes: { from: at, insert: text }, selection: { anchor: at + text.length } });
    view.focus();
  },
  topLine() {
    const block = view.lineBlockAtHeight(view.scrollDOM.scrollTop);
    const line = view.state.doc.lineAt(block.from).number;
    const frac = block.height ? (view.scrollDOM.scrollTop - block.top) / block.height : 0;
    return line + Math.max(0, Math.min(1, frac));
  },
  format(name) { if (view && commands[name]) { commands[name](); view.focus(); } },
  scrollToLine(n) {
    if (!view) return;
    const line = view.state.doc.line(Math.min(Math.max(1, n), view.state.doc.lines));
    view.dispatch({ selection: { anchor: line.from }, effects: EditorView.scrollIntoView(line.from, { y: "start", yMargin: 20 }) });
    view.focus();
  },
  openSearch() { view && openSearchPanel(view); },
  scrollRatio() {
    const s = view.scrollDOM; return s.scrollTop / Math.max(1, s.scrollHeight - s.clientHeight);
  },
  onScroll(cb) { view.scrollDOM.addEventListener("scroll", cb, { passive: true }); },
};
