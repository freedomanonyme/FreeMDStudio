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
  openSearch() { view && openSearchPanel(view); },
  scrollRatio() {
    const s = view.scrollDOM; return s.scrollTop / Math.max(1, s.scrollHeight - s.clientHeight);
  },
  onScroll(cb) { view.scrollDOM.addEventListener("scroll", cb, { passive: true }); },
};
