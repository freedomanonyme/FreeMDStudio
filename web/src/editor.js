// Source editor for FreeMDStudio, built on CodeMirror 6.
import { EditorView, keymap, lineNumbers, highlightActiveLine, drawSelection } from "@codemirror/view";
import { EditorState } from "@codemirror/state";
import { defaultKeymap, history, historyKeymap, indentWithTab } from "@codemirror/commands";
import { markdown } from "@codemirror/lang-markdown";
import { syntaxHighlighting, defaultHighlightStyle, HighlightStyle } from "@codemirror/language";
import { search, searchKeymap, openSearchPanel, highlightSelectionMatches } from "@codemirror/search";
import { tags as t } from "@lezer/highlight";

const mdStyle = HighlightStyle.define([
  { tag: t.heading1, fontWeight: "700", fontSize: "1.3em" },
  { tag: t.heading2, fontWeight: "700", fontSize: "1.15em" },
  { tag: [t.heading3, t.heading4, t.heading5, t.heading6], fontWeight: "700" },
  { tag: t.strong, fontWeight: "700" },
  { tag: t.emphasis, fontStyle: "italic" },
  { tag: t.strikethrough, textDecoration: "line-through" },
  { tag: [t.link, t.url], color: "var(--link)" },
  { tag: [t.monospace], fontFamily: "ui-monospace, SF Mono, Menlo, monospace", color: "var(--code-fg)" },
  { tag: [t.processingInstruction, t.meta, t.contentSeparator], color: "var(--muted)" },
  { tag: t.quote, color: "var(--muted)", fontStyle: "italic" },
]);

const theme = EditorView.theme({
  "&": { height: "100%", fontSize: "15px", backgroundColor: "var(--bg)", color: "var(--fg)" },
  ".cm-scroller": { fontFamily: "ui-monospace, SF Mono, Menlo, monospace", lineHeight: "1.6" },
  ".cm-content": { padding: "28px 0 120px", maxWidth: "var(--width)", margin: "0 auto", caretColor: "var(--accent)" },
  ".cm-gutters": { backgroundColor: "var(--bg)", color: "var(--muted)", border: "none" },
  ".cm-activeLine": { backgroundColor: "var(--active-line)" },
  ".cm-selectionBackground, &.cm-focused .cm-selectionBackground, ::selection": { backgroundColor: "var(--selection) !important" },
  ".cm-cursor": { borderLeftColor: "var(--accent)" },
  ".cm-panels": { backgroundColor: "var(--side)", color: "var(--fg)" },
  ".cm-searchMatch": { backgroundColor: "var(--mark)" },
  ".cm-searchMatch-selected": { backgroundColor: "var(--mark-current)" },
});

let view = null;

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

function insertBlock(text, selectFrom, selectLen) {
  const { state } = view;
  const r = state.selection.main;
  const line = state.doc.lineAt(r.from);
  const before = line.text.trim() ? "\n\n" : (line.number > 1 && state.doc.line(line.number - 1).text.trim() ? "\n" : "");
  const at = line.text.trim() ? line.to : line.from;
  const insert = before + text + "\n";
  const start = at + before.length + (selectFrom || 0);
  view.dispatch({ changes: { from: at, to: line.text.trim() ? at : line.to, insert },
                  selection: selectLen ? { anchor: start, head: start + selectLen } : { anchor: at + insert.length } });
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
};
window.FMVEditor = {
  create(parent, doc, onChange) {
    view = new EditorView({
      parent,
      state: EditorState.create({
        doc,
        extensions: [
          lineNumbers(), history(), drawSelection(), highlightActiveLine(), highlightSelectionMatches(),
          EditorView.lineWrapping, markdown(), search({ top: true }),
          syntaxHighlighting(mdStyle), syntaxHighlighting(defaultHighlightStyle, { fallback: true }),
          keymap.of([...defaultKeymap, ...historyKeymap, ...searchKeymap, indentWithTab]),
          theme,
          EditorView.updateListener.of((u) => { if (u.docChanged) onChange(u.state.doc.toString()); }),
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
