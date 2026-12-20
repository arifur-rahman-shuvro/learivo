// Browser end-to-end flows on the real screens. Uses e2e/main.tsx (in-memory data, a built-in
// signed-in student) served by the Vite dev server, so no account or network is needed.
// Flows: add questions, edit one, search, practice a session to the result, archive.
import { engine } from "./browser.mjs";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";

const PORT = 4183;
const BASE = `http://localhost:${PORT}/e2e/index.html`;
const server = spawn("npx", ["vite", "--port", String(PORT), "--strictPort"], { stdio: "ignore" });
const stop = () => server.kill();
process.on("exit", stop);
for (let i = 0; ; i++) {
  try {
    if ((await fetch(BASE)).ok) break;
  } catch {
    /* not up yet */
  }
  if (i > 80) throw new Error("Dev server did not start");
  await new Promise((r) => setTimeout(r, 300));
}

const problems = [];
const browser = await engine.launch();
const page = await browser.newPage({ viewport: { width: 390, height: 800 } });
page.setDefaultTimeout(8000);
page.setDefaultNavigationTimeout(40000); // reload/goto can be slow on shared CI runners
page.on("pageerror", (e) => problems.push(`page error: ${e.message}`));
let step = "start";
const expectText = async (text, scope = "main") => {
  const ok = await page
    .locator(scope)
    .getByText(text)
    .first()
    .waitFor()
    .then(
      () => true,
      () => false,
    );
  if (!ok) {
    // Show what the screen said in dialogs, alerts and toasts: the cause is usually there.
    const live = await page
      .evaluate(() =>
        [...document.querySelectorAll('[role="dialog"], [role="alert"], [role="status"]')]
          .map((e) => `${e.getAttribute("role")}: ${e.textContent.trim().slice(0, 700)}`)
          .join(" | "),
      )
      .catch(() => "");
    throw new Error(`Expected to see ${text}${live ? ` (on screen: ${live})` : ""}`);
  }
};

try {
  step = "open Questions";
  // The first load of a cold dev server (every module is compiled on first request) is slow on CI.
  await page.goto(`${BASE}#/questions`, { waitUntil: "networkidle", timeout: 40000 });
  await expectText("Add your first questions");

  step = "add three questions in the editor";
  for (const n of [1, 2, 3]) {
    await page.getByRole("button", { name: "Add question" }).first().click();
    await page.getByRole("button", { name: /Write one question/ }).click();
    await page.locator("#q-stem").fill(`Which is right in case ${n}?`);
    for (const i of [1, 2, 3, 4, 5]) {
      await page.getByLabel(`Option ${i} text`).fill(i === 1 ? "Right" : `Wrong ${i}`);
    }
    await page.getByLabel("Option 1 is correct").check();
    await page.getByRole("button", { name: "Save question" }).click();
    await expectText(`Which is right in case ${n}?`);
  }
  await expectText("3 questions");

  step = "edit a question";
  await page.getByText("Which is right in case 2?").first().click();
  await page.locator("#q-stem").fill("Which is right in the edited case?");
  await page.getByRole("button", { name: "Save question" }).click();
  await expectText("Which is right in the edited case?");
  if (await page.getByText("Which is right in case 2?").count()) {
    throw new Error("The old wording is still shown after the edit");
  }

  step = "practice a session";
  await page.goto(`${BASE}#/practice`);
  await page.getByRole("button", { name: /^Quick 10/ }).click();
  await expectText("Question 1 of 3");
  for (let n = 1; n <= 3; n++) {
    await expectText(`Question ${n} of 3`);
    await page.getByText("Right", { exact: true }).click();
    await page.getByRole("button", { name: "Check answer" }).click();
    await page.getByRole("button", { name: n === 3 ? /Finish|Submit/ : "Next" }).click();
  }
  await page.getByRole("button", { name: "Submit", exact: true }).click();
  await page.waitForTimeout(800);
  await expectText("Percentage");
  const result = await page.locator("main").innerText();
  if (!/Score\s+3 \/ 3/.test(result) || !/Percentage\s+100%/.test(result)) {
    throw new Error(`Result screen did not show 3 of 3 correct: ${result.slice(0, 700)}`);
  }

  step = "the session shows in Insights";
  await page.goto(`${BASE}#/insights`);
  await page.waitForTimeout(800);
  const insights = await page.locator("main").innerText();
  if (/No practice yet|Nothing yet/i.test(insights))
    throw new Error("Insights ignores the finished session");

  step = "archive and restore a question";
  await page.goto(`${BASE}#/questions`);
  await expectText("3 questions");
  await page.getByRole("button", { name: /^Actions: Which is right in case 3/ }).click();
  await page.getByRole("menuitem", { name: "Archive" }).click();
  await expectText("2 questions");
  await page.getByRole("tab", { name: "Archive" }).click();
  await expectText("Which is right in case 3?");
  await page.getByRole("button", { name: /^Actions: Which is right in case 3/ }).click();
  await page.getByRole("menuitem", { name: "Restore" }).click();
  await page.getByRole("tab", { name: "Questions" }).click();
  await expectText("3 questions");

  step = "import questions from pasted JSON";
  const records = [1, 2, 3, 4].map((n) => ({
    type: "sba",
    stem: `Imported question ${n}`,
    options: [{ text: "Right", correct: true }, { text: "Wrong A" }, { text: "Wrong B" }],
    subject: "Anatomy",
    tags: ["e2e"],
  }));
  await page.getByRole("button", { name: "Add question" }).first().click();
  await page.getByRole("button", { name: /Paste what AI gave you/ }).click();
  await page
    .locator("textarea")
    .first()
    .fill(JSON.stringify({ questions: records }));
  await page.getByRole("button", { name: "Check questions" }).click();
  await expectText("Preview (4 of 4)", "body");
  await page.getByRole("button", { name: "Import 4 questions" }).click();
  await expectText("7 questions");

  step = "build and sit an exam";
  await page.goto(`${BASE}#/practice`);
  await page.getByRole("button", { name: "Create an exam" }).click();
  await page.getByLabel("Title").fill("E2E exam");
  await page.getByLabel("Number of questions for rule 1").fill("4");
  await page.getByRole("button", { name: "Save exam" }).click();
  await expectText("E2E exam");
  await page.getByRole("button", { name: "Start exam" }).click();
  await expectText("Question 1 of 4");
  for (let n = 1; n <= 4; n++) {
    await expectText(`Question ${n} of 4`);
    // Answer the last question wrongly on purpose, so the score is 3 of 4.
    const pick =
      n === 4 ? page.getByText(/^Wrong/).first() : page.getByText("Right", { exact: true });
    await pick.click();
    if (n < 4) await page.getByRole("button", { name: "Next" }).click();
  }
  await page
    .getByRole("button", { name: /Finish|Submit/ })
    .first()
    .click();
  await page.getByRole("button", { name: "Submit", exact: true }).click();
  await expectText("Percentage");
  const exam = await page.locator("main").innerText();
  if (!/Score\s+3 \/ 4\s+Percentage\s+75%/.test(exam) || !/Wrong\s+1\b/.test(exam)) {
    throw new Error(`Exam result was not 3 of 4 with 1 wrong: ${exam.slice(0, 700)}`);
  }
  await page.getByRole("button", { name: "Practice missed questions" }).waitFor();

  step = "flashcard, note and glossary term";
  await page.goto(`${BASE}#/review`);
  const dialog = page.getByRole("dialog");
  await page.getByRole("button", { name: /^Flashcards/ }).click();
  await page.getByRole("button", { name: "New card" }).click();
  await dialog.locator("textarea").nth(0).fill("Which nerve supplies the deltoid?");
  await dialog.locator("textarea").nth(1).fill("The axillary nerve");
  await dialog.getByRole("button", { name: "Save card" }).click();
  // The question missed in the exam above was turned into a flashcard automatically.
  await expectText("2 cards");
  await expectText("Which nerve supplies the deltoid?");
  await page.goBack(); // the phone Back button returns to the Review hub
  await page.getByRole("button", { name: /^Notes/ }).click();
  await page.getByRole("button", { name: "New note" }).first().click();
  await dialog.locator("input").first().fill("Brachial plexus");
  await dialog.locator("textarea").first().fill("Roots C5 to T1");
  await dialog.getByRole("button", { name: "Save note" }).click();
  await expectText("Brachial plexus");
  await page.goBack();
  await page.getByRole("button", { name: /^Glossary/ }).click();
  await page.getByRole("button", { name: "New term" }).click();
  await dialog.locator("input").first().fill("Ischaemia");
  await dialog.locator("textarea").first().fill("Too little blood reaching a tissue");
  await dialog.getByRole("button", { name: /^Save/ }).click();
  await expectText("Ischaemia");
  await page.getByLabel("Search glossary").fill("zzz");
  if (await page.getByText("Ischaemia").count()) throw new Error("Glossary search did not filter");

  step = "Brain Gym: a Streak run from your own questions";
  await page.goto(`${BASE}#/games/brain/streak`, { waitUntil: "networkidle" });
  await page.getByRole("button", { name: "Start", exact: true }).click();
  await page.getByRole("group", { name: "Answers" }).getByRole("button").first().click();
  await page.getByTestId("verdict").waitFor();
  await page.getByRole("button", { name: /^(Next|See result)$/ }).click();
  step = "Mini racing starts and pauses";
  await page.goto(`${BASE}#/games/break/racing`, { waitUntil: "networkidle" });
  await page.getByRole("button", { name: "Start", exact: true }).click();
  await page.waitForTimeout(1200);
  await page.getByRole("button", { name: "Pause" }).click();
  await page.getByTestId("pause").waitFor();
  step = "the games list has no Coming soon tile";
  await page.goto(`${BASE}#/games/brain`, { waitUntil: "networkidle" });
  await expectText("Streak run");
  if (await page.getByText(/coming soon/i).count()) throw new Error("A Coming soon tile is back");

  step = "PDF reader: open the Study tile, add a real PDF";
  await page.goto(`${BASE}#/study`, { waitUntil: "networkidle" });
  await page.getByRole("button", { name: /PDF reader/ }).click();
  await expectText("No PDFs yet");
  await page.getByTestId("pdf-file").setInputFiles("e2e/fixtures/sample.pdf");
  await page.getByRole("group", { name: "Page 1" }).waitFor();
  const inked = async (n) =>
    page.waitForFunction((k) => {
      const c = document.querySelector(`[data-page="${k}"] canvas`);
      if (!c || !c.width) return false;
      const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
      for (let i = 0; i < d.length; i += 4) if (d[i] < 120) return true;
      return false;
    }, n);
  await inked(1);
  await page.getByText("Cardiac cycle - part 1").first().waitFor({ state: "attached" });
  await expectText("1 / 8", "body");

  step = "PDF reader: no automatic accessibility problems";
  await page.addScriptTag({ content: readFileSync("node_modules/axe-core/axe.min.js", "utf8") });
  const axeProblems = async (label) => {
    const found = await page.evaluate(async () => {
      const r = await window.axe.run(document.body);
      return r.violations.map(
        (v) =>
          `${v.id}: ${v.nodes.map((n) => `${n.target.join(" ")} ${n.any.map((a) => a.message).join(" ")}`).join(" | ")}`,
      );
    });
    if (found.length) throw new Error(`${label}: ${found.join("; ")}`);
  };
  await axeProblems("reader");
  await page.getByRole("button", { name: /Contents, pages/ }).click();
  await page.getByRole("radio", { name: /Pages/ }).click();
  await page.waitForTimeout(400);
  await axeProblems("pages panel");
  await page.keyboard.press("Escape");
  await page.waitForTimeout(400);

  step = "PDF reader: scroll, jump with contents, search";
  await page.getByLabel("Go to page").fill("5");
  await expectText("5 / 8", "body");
  await inked(5);
  await page.getByRole("button", { name: /Contents, pages/ }).click();
  await page.getByRole("button", { name: /Renal function/ }).click();
  await expectText("3 / 8", "body");
  await page.getByRole("button", { name: "Search in this book" }).click();
  await page.getByRole("searchbox", { name: "Search in this book" }).fill("glucose");
  await page.keyboard.press("Enter");
  await expectText("Match 1 of", "body");
  if (!(await page.locator(".pdf-mark-active").count())) {
    await page.waitForSelector(".pdf-mark-active");
  }
  await page.getByRole("button", { name: "Close search" }).click();

  step = "PDF reader: highlight, flashcard, night mode";
  await page.getByLabel("Go to page").fill("1");
  await inked(1);
  const select = (word) =>
    page.evaluate((w) => {
      const spans = [...document.querySelectorAll(".textLayer span")];
      const el = spans.find((s) => s.textContent.includes(w));
      const r = document.createRange();
      r.selectNodeContents(el.firstChild);
      const s = getSelection();
      s.removeAllRanges();
      s.addRange(r);
    }, word);
  await select("Mitochondria");
  await page.getByRole("toolbar", { name: "Selected text" }).waitFor();
  const slim = await page.evaluate(() => {
    const sel = document.querySelector(".pdf-sel")?.getBoundingClientRect();
    const span = [...document.querySelectorAll(".textLayer span")].find((x) =>
      x.textContent.includes("Mitochondria"),
    );
    return { sel: sel?.height ?? 0, span: span.getBoundingClientRect().height };
  });
  if (!(slim.sel > 0 && slim.sel < slim.span))
    throw new Error(`Selection is not slimmer than the text box: ${JSON.stringify(slim)}`);
  await page.getByRole("button", { name: "Highlight: yellow" }).click();
  await page.waitForSelector("[data-highlight]");
  await page.getByRole("button", { name: "Undo" }).click();
  await page.waitForFunction(() => !document.querySelector("[data-highlight]"));
  await select("Mitochondria");
  await page.getByRole("button", { name: "Highlight: yellow" }).click();
  await page.waitForSelector("[data-highlight]");
  await page.evaluate(() => getSelection().removeAllRanges());
  const hl = await page.locator("[data-highlight]").first().boundingBox();
  await page.mouse.click(hl.x + hl.width / 2, hl.y + hl.height / 2);
  await page.getByRole("toolbar", { name: "Highlight" }).waitFor();
  await page
    .getByRole("button", { name: "Undo" })
    .waitFor({ state: "detached", timeout: 15000 })
    .catch(() => undefined);
  await page.getByRole("button", { name: "Close", exact: true }).click();
  await select("Mitochondria");
  await page.getByRole("button", { name: "Flashcard", exact: true }).click();
  const backBox = page.getByLabel(/Back \(the answer\)/);
  await backBox.click();
  await page.keyboard.type("Makes the energy"); // real key presses, like a person typing
  const typed = await backBox.inputValue();
  if (typed !== "Makes the energy") {
    const state = await page.evaluate(() => ({
      focus: `${document.activeElement?.tagName} ${document.activeElement?.className}`.slice(0, 80),
      boxes: [...document.querySelectorAll("textarea")].map((t) => t.value),
      dialogs: document.querySelectorAll('[role="dialog"]').length,
    }));
    throw new Error(
      `The back of the card did not keep its text: "${typed}" (${JSON.stringify(state)})`,
    );
  }
  await page.getByRole("button", { name: "Save flashcard" }).click();
  await expectText("Flashcard saved", "body");
  await page.getByRole("button", { name: "Display" }).click();
  await page
    .getByRole("radio", { name: "Night" })
    .check({ force: true })
    .catch(async () => {
      await page.getByText("Night", { exact: true }).click();
    });
  await page.keyboard.press("Escape");
  // Night is either a live filter (Safari) or baked into the picture (Chrome, Firefox): the page,
  // white before, must now be mostly dark.
  await page
    .waitForFunction(() => {
      const c = document.querySelector("[data-page='1'] canvas");
      if (c.style.filter.includes("invert")) return true;
      const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
      let sum = 0;
      let n = 0;
      for (let i = 0; i < d.length; i += 4 * 97) {
        sum += d[i];
        n++;
      }
      return sum / n < 110;
    })
    .catch(() => {
      throw new Error("Night mode did not change the page");
    });
  await page.waitForTimeout(700); // let the closing dialog finish fading
  await axeProblems("night reader");
  await select("Line 2");
  await page.getByRole("toolbar", { name: "Selected text" }).waitFor();
  await axeProblems("selection toolbar");
  await page.evaluate(() => getSelection().removeAllRanges());
  await page.getByRole("region", { name: /Pages of/ }).focus();
  await page.keyboard.press("End");
  await expectText("8 / 8", "body");
  await page.keyboard.press("Home");
  await expectText("1 / 8", "body");
  await page.getByLabel("Go to page").fill("4");
  await expectText("4 / 8", "body");
  await page.waitForTimeout(1000);

  step = "PDF reader: reload returns to the same page with the highlight";
  await page.reload({ waitUntil: "networkidle" });
  await expectText("4 / 8", "body");
  await page.getByLabel("Go to page").fill("1");
  await page.waitForSelector("[data-highlight]");

  step = "PDF reader: Highlight mode (orange), pen writing kept after reload, eraser";
  await page.getByRole("button", { name: "Mark up: highlight and write" }).click();
  await page.getByRole("button", { name: "Highlight", exact: true }).click();
  await page.getByRole("button", { name: "Highlight colour: orange" }).click();
  await select("Line 2");
  await page.waitForFunction(
    () => document.querySelectorAll("[data-highlight]").length >= 2,
    null,
    {
      timeout: 8000,
    },
  );
  await page.getByRole("button", { name: "Pen", exact: true }).click();
  await page.getByRole("button", { name: "Pen colour: red" }).click();
  await page.addScriptTag({ content: readFileSync("node_modules/axe-core/axe.min.js", "utf8") }); // the reload dropped it
  await axeProblems("mark up tools, pen");
  const ink = await page.locator("[data-page='1'] .pdf-ink").boundingBox();
  const y0 = Math.max(ink.y, 0) + 140;
  await page.mouse.move(ink.x + ink.width * 0.2, y0);
  await page.mouse.down();
  for (let i = 1; i <= 8; i++)
    await page.mouse.move(ink.x + ink.width * (0.2 + i * 0.05), y0 + Math.sin(i) * 12);
  await page.mouse.up();
  await page.waitForSelector("[data-stroke]");
  await page.waitForTimeout(900);
  await page.reload({ waitUntil: "networkidle" });
  await page.getByLabel("Go to page").fill("1");
  await page.waitForSelector("[data-stroke]");
  const kept = await page.locator("[data-highlight]").count();
  if (kept < 2) throw new Error(`Highlights were not kept after reload (${kept})`);
  await page.getByRole("button", { name: "Mark up: highlight and write" }).click();
  await page.getByRole("button", { name: "Eraser", exact: true }).click();
  // Press the eraser on the first point of the line, which is certainly on it.
  const start = await page.evaluate(() => {
    const d = document.querySelector("[data-stroke]").getAttribute("d");
    const [, x, y] = d.match(/^M ([\d.]+) ([\d.]+)/);
    const r = document.querySelector("[data-page='1'] .pdf-ink").getBoundingClientRect();
    return { x: r.left + Number(x), y: r.top + Number(y) };
  });
  await page.mouse.click(start.x, start.y);
  await page.waitForFunction(() => !document.querySelector("[data-stroke]"), null, {
    timeout: 5000,
  });
  await page.getByRole("button", { name: "Back to your PDFs" }).click();
  await expectText("sample");
  await expectText("2 highlights", "main");

  step = "PDF reader: a locked PDF asks for its password";
  await page.getByTestId("pdf-file").setInputFiles("e2e/fixtures/locked.pdf");
  await page.getByLabel("Password").fill("wrong");
  await page.getByRole("button", { name: "Open", exact: true }).click();
  await expectText("That password is not right.", "body");
  await page.getByLabel("Password").fill("secret");
  await page.getByRole("button", { name: "Open", exact: true }).click();
  await page.getByRole("group", { name: "Page 1" }).waitFor();
  await inked(1);
  await page.goto(`${BASE}#/study`, { waitUntil: "networkidle" });

  step = "keyboard: a dialog opens, keeps focus inside, closes with Escape and gives focus back";
  await page.goto(`${BASE}#/home`, { waitUntil: "networkidle" });
  const opener = page.getByRole("button", { name: "Search and commands" });
  await opener.focus();
  await page.keyboard.press("Enter");
  const palette = page.getByRole("dialog", { name: "Search and commands" });
  await palette.waitFor();
  for (let i = 0; i < 6; i++) {
    await page.keyboard.press("Tab");
    const inside = await page.evaluate(() => !!document.activeElement?.closest("[role=dialog]"));
    if (!inside) throw new Error("Focus escaped the dialog while it was open");
  }
  await page.keyboard.press("Escape");
  await palette.waitFor({ state: "hidden" });
  const back = await page.evaluate(() => document.activeElement?.getAttribute("aria-label"));
  if (back !== "Search and commands")
    throw new Error(`Focus was not given back (it is on ${back})`);

  step = "offline: download a copy, then edit and add with no connection";
  const ctx2 = await browser.newContext({ viewport: { width: 390, height: 800 } });
  const off = await ctx2.newPage();
  off.setDefaultTimeout(8000);
  off.setDefaultNavigationTimeout(40000);
  off.on("pageerror", (e) => problems.push(`offline page error: ${e.message}`));
  const OFFLINE = `http://localhost:${PORT}/e2e/offline.html`;
  const seen = async (text, scope = "main") => {
    await off.locator(scope).getByText(text).first().waitFor();
  };
  const dbHolds = (stem) =>
    off.evaluate(async (t) => {
      const r = await window.__bank.list({
        search: "",
        status: "active",
        nodeId: null,
        unclassified: false,
        qtypes: [],
        difficulties: [],
        tagId: null,
        collectionId: null,
        sort: "updated",
        offset: 0,
        limit: 50,
      });
      return r.items.some((q) => q.stem === t);
    }, stem);
  await off.goto(`${OFFLINE}#/questions`, { waitUntil: "networkidle" });
  await off.getByRole("button", { name: "Add question" }).first().click();
  await off.getByRole("button", { name: /Paste what AI gave you/ }).click();
  const recs = [1, 2, 3].map((n) => ({
    type: "sba",
    stem: `Offline source ${n}`,
    options: [{ text: "Right", correct: true }, { text: "Wrong A" }, { text: "Wrong B" }],
    subject: "Anatomy",
  }));
  await off
    .locator("textarea")
    .first()
    .fill(JSON.stringify({ questions: recs }));
  await off.getByRole("button", { name: "Check questions" }).click();
  await off.getByRole("button", { name: "Import 3 questions" }).click();
  await seen("3 questions");
  await off.keyboard.press("Escape");
  await off
    .getByRole("button", { name: /^Saved/ })
    .first()
    .click();
  await off.getByRole("button", { name: "Update copy" }).click();
  await seen("3 questions, updated", "body");
  await off.keyboard.press("Escape");

  step = "offline: edit one question and add one";
  await ctx2.setOffline(true);
  await off.getByText("Offline source 2").first().click();
  await off.locator("#q-stem").fill("Edited while offline");
  await off.getByRole("button", { name: "Save question" }).click();
  await seen("Edited while offline");
  await off.getByRole("button", { name: "Add question" }).first().click();
  await off.getByRole("button", { name: /Write one question/ }).click();
  await off.locator("#q-stem").fill("Added while offline");
  for (const i of [1, 2, 3, 4, 5]) {
    await off.getByLabel(`Option ${i} text`).fill(i === 1 ? "Right" : `Wrong ${i}`);
  }
  await off.getByLabel("Option 1 is correct").check();
  await off.getByRole("button", { name: "Save question" }).click();
  await seen("Added while offline");
  await seen("4 questions");
  await off.getByRole("button", { name: /2 waiting to sync/ }).waitFor();
  if (await dbHolds("Added while offline"))
    throw new Error("Offline changes reached the database while offline");

  step = "offline: changes are sent when the connection returns";
  await ctx2.setOffline(false);
  await off
    .getByRole("button", { name: /^Saved/ })
    .first()
    .waitFor();
  for (let i = 0; i < 40 && !(await dbHolds("Added while offline")); i++)
    await off.waitForTimeout(250);
  if (!(await dbHolds("Added while offline")))
    throw new Error("The added question never reached the database");
  if (!(await dbHolds("Edited while offline")))
    throw new Error("The edit never reached the database");
  if (await dbHolds("Offline source 2"))
    throw new Error("The old wording is still in the database");
  await ctx2.close();
} catch (e) {
  problems.push(`${step}: ${e.message}`);
  try {
    problems.push((await page.locator("main").innerText()).slice(0, 600));
  } catch {
    /* page gone */
  }
} finally {
  await browser.close();
  stop();
}

if (problems.length) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log(
  "End-to-end flows passed: add, edit, practice, results, insights, archive, restore, import, exam, flashcard, note, glossary, games, PDF reader, offline edit and sync",
);
