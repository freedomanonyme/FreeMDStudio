// FreeMDStudio automated tests. Run by scripts/test.sh inside the real app (WebKit + CodeMirror).
// Each test builds a document, acts like a user, and checks the result. Results go back to the app.
(async () => {
  const results = [];
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const lines = () => FMVEditor.get().split("\n");
  async function load(md, m = "edit") { setMode(m); FMVEditor.set(md); source = md; renderPreview(false); await wait(80); }
  async function test(name, fn) {
    try { const msg = await fn(); results.push({ name, ok: msg === true || msg === undefined, detail: msg === true ? "" : String(msg ?? "") }); }
    catch (e) { results.push({ name, ok: false, detail: "exception: " + e.message }); }
  }
  const eq = (a, b) => a === b ? true : `attendu ${JSON.stringify(b)}, obtenu ${JSON.stringify(a)}`;
  const key = (k, shift = false) => document.querySelector(".cm-content").dispatchEvent(
    new KeyboardEvent("keydown", { key: k, keyCode: k === "Enter" ? 13 : k === "Tab" ? 9 : 0, shiftKey: shift, bubbles: true, cancelable: true }));
  const posOf = (s) => FMVEditor.get().indexOf(s);

  // ---- Format bar ----
  for (const [cmd, before, sel, after] of [
    ["bold", "un mot ici", "mot", "un **mot** ici"],
    ["italic", "un mot ici", "mot", "un *mot* ici"],
    ["strike", "un mot ici", "mot", "un ~~mot~~ ici"],
    ["code", "un mot ici", "mot", "un `mot` ici"],
    ["bold", "un **mot** ici", "mot", "un mot ici"],
    ["h1", "Titre", "Titre", "# Titre"],
    ["h2", "# Titre", "Titre", "## Titre"],
    ["h2", "## Titre", "Titre", "Titre"],
    ["bullet", "élément", "élément", "- élément"],
    ["number", "a\nb", "a\nb", "1. a\n2. b"],
    ["task", "faire", "faire", "- [ ] faire"],
    ["task", "- faire", "faire", "- [ ] faire"],
    ["quote", "citation", "citation", "> citation"],
    ["link", "site", "site", "[site](https://)"],
  ]) {
    await test(`format ${cmd} : « ${before.replace(/\n/g, "⏎")} »`, async () => {
      await load(before);
      const p = posOf(sel); FMVEditor.select(p, p + sel.length); FMVEditor.format(cmd); await wait(20);
      return eq(FMVEditor.get(), after);
    });
  }

  // ---- Block insertion (rule, table, code block) ----
  for (const [name, doc, line, expected] of [
    ["ligne sur un paragraphe", "Para un\n\nPara deux", 1, "Para un\n\n---\n\nPara deux"],
    ["ligne sur ligne vide", "Para un\n\n\nPara deux", 2, "Para un\n\n---\n\nPara deux"],
    ["ligne en fin", "Para un", 1, "Para un\n\n---\n"],
    ["ligne dans un doc vide", "", 1, "---\n"],
  ]) {
    await test(`insertion ${name}`, async () => {
      await load(doc); if (doc) FMVEditor.cursorToLineEnd(line); FMVEditor.format("rule"); await wait(20);
      return eq(FMVEditor.get(), expected);
    });
  }
  await test("deux clics sur Ligne = deux lignes, pas plus", async () => {
    await load("Para"); FMVEditor.cursorToLineEnd(1); FMVEditor.format("rule"); FMVEditor.format("rule"); await wait(20);
    return eq((FMVEditor.get().match(/^---$/gm) || []).length, 2);
  });

  // ---- Smart lists ----
  await test("Entrée prolonge une case à cocher", async () => {
    await load("- [ ] un"); FMVEditor.cursorToLineEnd(1); key("Enter"); await wait(20); return eq(lines()[1], "- [ ] ");
  });
  await test("Entrée sur case vide termine la liste", async () => {
    await load("- [ ] un"); FMVEditor.cursorToLineEnd(1); key("Enter"); key("Enter"); await wait(20);
    return FMVEditor.get().includes("- [ ] \n") ? "la case vide est restée" : true;
  });
  await test("Entrée prolonge une numérotation", async () => {
    await load("1. un"); FMVEditor.cursorToLineEnd(1); key("Enter"); await wait(20); return eq(lines()[1], "2. ");
  });

  // ---- Format detection at the cursor ----
  for (const [doc, at, expect] of [
    ["- [ ] Repères", 0, "task"], ["- [ ] Repères", 8, "task"], ["- puce", 3, "bullet"],
    ["du **gras** ici", 6, "bold"], ["## Titre", 4, "h2"], ["a\n\n---\n\nb", 4, "rule"], ["> cite", 3, "quote"],
  ]) {
    await test(`détection « ${doc.replace(/\n/g, "⏎")} » @${at} → ${expect}`, async () => {
      await load(doc); const f = FMVEditor.formatsAt(at); return f.includes(expect) ? true : `obtenu ${f}`;
    });
  }
  await test("« [Diapo 2] » sans adresse n'allume pas Lien", async () => {
    await load("voir [Diapo 2] et [Diapo 15]"); const f = FMVEditor.formatsAt(8); return f.includes("link") ? `obtenu ${f}` : true;
  });
  await test("un vrai lien allume Lien", async () => {
    await load("voir [site](https://x.org)"); const f = FMVEditor.formatsAt(7); return f.includes("link") ? true : `obtenu ${f}`;
  });
  await test("une case n'allume pas Puce", async () => {
    await load("- [ ] x"); const f = FMVEditor.formatsAt(0); return f.includes("bullet") ? `obtenu ${f}` : true;
  });

  // ---- Preview: checkboxes ----
  for (const [name, doc] of [["serrée", "- [ ] a\n- [ ] b"], ["aérée", "- [ ] a\n\n- [ ] b"]]) {
    await test(`aperçu : liste ${name} = cases sans puce`, async () => {
      await load(doc, "read");
      const items = [...doc.matchAll(/- \[/g)].length, tasks = document.querySelectorAll("#doc li.task").length;
      return eq(tasks, items);
    });
  }
  await test("cocher dans l'aperçu (liste aérée) modifie la bonne ligne", async () => {
    await load("- [ ] a\n\n- [ ] b", "read"); document.querySelectorAll("#doc li.task input")[1].click(); await wait(20);
    return eq(source, "- [ ] a\n\n- [x] b");
  });
  await test("une case dans un bloc de code n'est pas comptée", async () => {
    await load("```\n- [ ] pas une tâche\n```\n\n- [ ] vraie", "read");
    document.querySelector("#doc li.task input").click(); await wait(20);
    return eq(source, "```\n- [ ] pas une tâche\n```\n\n- [x] vraie");
  });

  // ---- Preview ↔ source mapping ----
  const rich = "# T\n\n> [!NOTE]\n> n\n\nTexte.[^1]\n\n```mermaid\nflowchart LR\nA-->B\n```\n\n$$\nx^2\n$$\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n---\n\n## Fin\n\n[^1]: note";
  await test("chaque bloc de l'aperçu a sa ligne source", async () => {
    await load(rich, "split"); await wait(300);
    const blocks = [...document.querySelectorAll("#doc > *")].filter((e) => !e.classList.contains("footnotes")).length;
    return eq(blockStarts.length, blocks);
  });
  await test("le titre « Fin » pointe vers sa ligne", async () => {
    await load(rich, "split");
    const blocks = [...document.querySelectorAll("#doc > *")].filter((e) => !e.classList.contains("footnotes"));
    const i = blocks.findIndex((e) => e.textContent === "Fin");
    return eq(lines()[blockStarts[i] - 1], "## Fin");
  });

  // ---- Rendering rules ----
  await test("« --- » en tête n'est pas un en-tête YAML", async () => {
    await load("---\nPara\n---\nEncore", "read"); return document.querySelector("#doc").textContent.includes("Encore") ? true : "texte masqué";
  });
  await test("un vrai en-tête YAML est masqué", async () => {
    await load("---\ntitle: x\n---\n# Corps", "read"); return document.querySelector("#doc").textContent.includes("title") ? "en-tête visible" : true;
  });
  await test("[→ diapo 2] reste du texte", async () => {
    await load("*[→ diapo 2]*", "read"); return document.querySelector("#doc a") ? "devenu un lien" : true;
  });
  await test("Mermaid est dessiné", async () => {
    await load("```mermaid\nflowchart LR\nA-->B\n```", "read"); await wait(1500);
    return document.querySelector("#doc svg") ? true : "pas de dessin";
  });
  await test("formule KaTeX rendue", async () => {
    await load("$x^2$", "read"); return document.querySelector("#doc .katex") ? true : "pas de formule";
  });

  // ---- Edit mode (live preview) ----
  await test("mode Modifier : marques ** cachées hors de la ligne active", async () => {
    await load("du **gras**\n\nautre", "edit"); FMVEditor.cursorToLineEnd(3); await wait(50);
    return document.querySelector(".cm-content").textContent.includes("**") ? "marques visibles" : true;
  });
  await test("mode Modifier : case cliquable dans l'éditeur", async () => {
    await load("- [ ] a\n\nfin", "edit"); FMVEditor.cursorToLineEnd(3); await wait(50);
    document.querySelector(".cm-task-box").dispatchEvent(new MouseEvent("mousedown", { bubbles: true, cancelable: true })); await wait(20);
    return eq(lines()[0], "- [x] a");
  });
  await test("Côte à côte : Markdown brut visible", async () => {
    await load("du **gras**\n\nautre", "split"); FMVEditor.cursorToLineEnd(3); await wait(50);
    return document.querySelector(".cm-content").textContent.includes("**") ? true : "marques cachées";
  });

  // ---- Find ----
  await test("recherche sans accents : « presentation » trouve « présentation »", async () => {
    await load("Une présentation, deux présentations.", "read"); search("presentation"); return eq(hits.length, 2);
  });

  window.webkit.messageHandlers.testResults.postMessage(results);
})();
