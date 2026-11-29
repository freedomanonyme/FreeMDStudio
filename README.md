<p align="center"><img src="docs/icon.png" width="128" alt="FreeMDStudio icon"></p>

<h1 align="center">FreeMDStudio</h1>

<p align="center"><b>Free Markdown viewer &amp; editor for the Mac.</b><br>
No ads. No account. No tracking.</p>

<p align="center"><a href="https://github.com/freedomanonyme/FreeMDStudio/releases/latest"><b>Download for macOS</b></a> · <a href="docs/INSTALL.md">How to install</a></p>

<p align="center"><img src="docs/screenshot-light.png" width="760" alt="FreeMDStudio showing a Markdown file"></p>

## Why

Good Markdown apps cost money, and free ones show ads. FreeMDStudio reads and edits your files beautifully, for free, for everyone. It is made for notes, documentation, and files written by AI assistants such as Claude or ChatGPT.

## Features

**Read**
- Clean typography — light or dark in one click from the toolbar (⇧⌘D), plus sepia and automatic themes; narrow, medium or wide reading width.
- **Mermaid diagrams**, **math** (KaTeX: `$…$` and `$$…$$`), **highlighted code** with a copy button.
- GitHub **alerts** (`> [!NOTE]`, `> [!WARNING]`…), **footnotes**, tables, task lists.
- **Table of contents** that follows you as you read (⌃⌘S). Word count and reading time.
- **Find** (⌘F), with every match highlighted.
- **Text size**: ⌘+ and ⌘−, or hold Control (or Command) and turn the mouse wheel, like in Word; pinch on a trackpad.
- **Wiki links** — `[[page]]` opens `page.md` from the same folder tree (Obsidian-style notes).
- **Live reload** — the page updates as soon as another app, or an AI assistant, changes the file.

**Write**
- Three modes: **Read** (⌘1), **Side by Side** (⌘2) and **Edit** (⌘3); ⌘E switches between reading and editing.
- **Edit in the formatted text**: in Edit mode, headings, bold, links, checkboxes, bullets and quotes look like the final document; the Markdown only shows on the line you're editing (like Obsidian or Typora). Side by Side keeps raw Markdown next to the preview.
- **Double-click** anywhere in the preview to edit that spot.
- A **format bar** and a **Format** menu — headings, bold, italic, lists, checklists, links, images, tables, code — so you don't need to know Markdown by heart (⌘B, ⌘I, ⌘K…). Buttons light up for the formatting at the cursor.
- The table of contents works in every mode and jumps to the right line in the editor.
- A **writing-friendly editor**: normal font, Markdown symbols dimmed, line numbers optional; undo, search and replace.
- **Smart lists**: Return continues a list, a numbering or a checklist; Return on an empty item ends it; Tab / Shift-Tab indent.
- **Smart paste**: paste a web address over selected text to make a link; paste or drop an image and it's saved in an `images` folder next to your file.
- Side by Side keeps the preview on the paragraph you're editing.
- **Autosave**, like Notes. New documents (⌘N), Save As, Open Recent.
- Tick a checkbox in the preview and the file is updated.
- Text in square brackets that is not a link, such as `[Slide 2]`, stays plain text.

**Share**
- Print or **export to PDF** (⌘P), diagrams included. **Export to HTML** (⇧⌘E).

**Respect**
- Free and open source. No ads, no account, no tracking.
- **One-click updates** (FreeMDStudio › Check for Updates…), without the macOS warning again.
- English and French interface. Apple Silicon and Intel, macOS 13 or later.

<p align="center"><img src="docs/screenshot-dark.png" width="760" alt="Side by side editing with diagram and math, dark theme"></p>

## Install

Download the `.dmg`, drag FreeMDStudio to Applications, open it. The first time, macOS asks you to confirm because the app is not on the App Store: see **[How to install](docs/INSTALL.md)** — it takes one minute, once.

## Build from source

Requires the Xcode Command Line Tools (`xcode-select --install`).

```sh
(cd web && npm ci && npm run build)   # only if you change web/src
scripts/build.sh      # build/FreeMDStudio.app
scripts/test.sh       # automated tests in the real app (must all pass)
scripts/make-dmg.sh   # runs the tests, then dist/FreeMDStudio-<version>.dmg
```

## Privacy

FreeMDStudio connects to the internet only when you choose **Check for Updates…** (it asks GitHub for the latest release). It reads the files you open and writes only the files you edit.

If you turn on **Avoid “Apple Could Not Verify…” on .md Files** (offered at first launch), a small background helper removes the macOS download flag from `.md` and `.markdown` files in Downloads, Documents and Desktop, so they open without a warning. It touches nothing else and can be turned off from the FreeMDStudio menu.

## Credits

Built with [marked](https://github.com/markedjs/marked), [CodeMirror](https://codemirror.net), [highlight.js](https://highlightjs.org), [KaTeX](https://katex.org) and [Mermaid](https://mermaid.js.org) (all MIT or BSD). Icon and app: MIT license, see [LICENSE](LICENSE).
