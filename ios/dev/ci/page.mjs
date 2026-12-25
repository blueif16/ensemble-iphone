// What a build found, as one page: the errors, the ways through the app (walked.mjs), the pictures side by side, and how long it took.
//   node ios/dev/ci/page.mjs OUT      OUT/result/index.html, and in short on the run's own page at GitHub (GITHUB_STEP_SUMMARY)
import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { count, only } from "./errors.mjs";
import { DEVICES, PAGES } from "./pages.mjs";
import { walked } from "./walked.mjs";

const out = process.argv[2], repo = new URL("../../../", import.meta.url);
const text = (name) => (existsSync(join(out, name)) ? readFileSync(join(out, name), "utf8") : null);
const has = (name) => JSON.parse(text(name)); // null for a part that hasn't come to its end
const code = (s) => s.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);

const found = has("errors.json"), pictures = has("pictures.json"), ways = has("walk.json") && walked(has("walk.json"));
const compiled = found && !found.errors.length;
// `part`: what this run was asked for, when it isn't all of it
const part = process.env.WAYS ? "walk" : (process.env.PART ?? "all"), asked = (which) => part === "all" || part === which;
const none = (which, what) => (!asked(which) ? `${what} weren't asked for in this run.` : compiled ? `${what} didn't come to their end. The run's log says how far they came.` : `${what} weren't started: the app has to compile first.`);

const there = pictures?.filter((x) => x.file).length;
const same = pictures?.filter((x) => x.same) ?? [];
const last = execFileSync("git", ["log", "-1", "--format=%h  %s"], { cwd: repo, encoding: "utf8" }).trim();

const short = [
  found ? `${count(found.errors.length, "error")}, ${count(found.warnings.length, "warning")}` : "Compiling didn't come to its end",
  ways?.short,
  pictures && `${there} of ${pictures.length} pictures`,
].filter(Boolean).join(", ");

// ---------- the page ----------

const list = (all) => `<ul class="list">${all.map((x) => `<li><code>${code(x.at || "Xcode")}</code><pre>${code(x.text)}${only(x)}</pre></li>`).join("")}</ul>`;
const its = (page, device, look) => pictures.find((x) => x.page === page && x.device === device && x.look === look);
function figure(x, { folder, name }) {
  const what = `${name}, ${{ light: "light", dark: "dark", "largest-text": "largest text" }[x.look]}`;
  const picture = x.file ? `<a href="${x.file}"><img src="${x.file}" alt="${x.page}, ${what}" loading="lazy"></a>` : `<p class="missing">${code(x.why ?? "No picture")}</p>`;
  return `<figure class="${folder}">${picture}<figcaption>${what}${x.same ? `<b>exactly the same as ${x.same}</b>` : ""}</figcaption></figure>`;
}
const row = (page, looks) => `<h3>${page.name} <code>${code(decodeURIComponent(page.address))}</code></h3>
<div class="row">${DEVICES.flatMap((d) => looks.map((look) => figure(its(page.name, d.folder, look), d))).join("")}</div>`;

const html = `<!doctype html>
<html lang="en">
<meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>The iPhone app, compiled, used and photographed</title>
<style>
:root { color-scheme: light dark; --line: light-dark(#ddd, #3a3a3a); --quiet: light-dark(#666, #a5a5a5); --bad: light-dark(#b3261e, #ff8a80); }
body { font: 15px/1.5 -apple-system, system-ui, sans-serif; margin: 0 auto; padding: 32px; max-width: 1720px; }
h1 { font-size: 26px; margin: 0 0 4px; }
h2 { font-size: 20px; margin: 48px 0 8px; }
h3 { font-size: 15px; margin: 28px 0 8px; }
p { margin: 4px 0; }
code, pre { font: 12.5px/1.5 ui-monospace, monospace; overflow-wrap: anywhere; }
code { color: var(--quiet); }
pre { margin: 0; white-space: pre-wrap; }
nav a { margin-right: 12px; }
.quiet { color: var(--quiet); }
.bad { color: var(--bad); }
.list { list-style: none; padding: 0; }
.list li { border-top: 1px solid var(--line); padding: 8px 0; }
.row { display: flex; gap: 16px; overflow-x: auto; padding-bottom: 8px; }
figure { margin: 0; flex: none; width: 232px; }
figure.ipad { width: 380px; }
img { display: block; width: 100%; border: 1px solid var(--line); border-radius: 12px; box-sizing: border-box; }
figcaption { font-size: 13px; color: var(--quiet); margin-top: 4px; }
figcaption b { display: block; color: var(--bad); font-weight: 600; overflow-wrap: anywhere; }
figcaption b.quiet { color: var(--quiet); }
figcaption i { display: block; font-style: normal; font-weight: 600; color: light-dark(#111, #eee); }
.good { color: light-dark(#1e7a34, #7fd694); }
.order { flex: none; width: 320px; font-size: 13px; }
.order ol { padding-left: 24px; margin: 4px 0; }
.missing { border: 1px dashed var(--bad); border-radius: 12px; padding: 12px; min-height: 200px; white-space: pre-wrap; overflow-wrap: anywhere; font-size: 13px; }
</style>
<h1>The iPhone app, compiled, used and photographed</h1>
<p>${short}.</p>
<p class="quiet"><code>${code(last)}</code> ${text("xcode") ?? ""}</p>
<nav><a href="#compiling">Compiling</a><a href="#ways">Ways</a><a href="#states">States</a><a href="#order">Read out</a><a href="#pictures">Pictures</a><a href="#largest">Largest text</a><a href="#time">Time</a></nav>

<h2 id="compiling">Compiling</h2>
<p class="quiet">Debug for the simulator and Release for a phone, unsigned. All that Xcode said: <a href="xcode/sim.txt">simulator</a>, <a href="xcode/phone.txt">phone</a>.</p>
${!found ? `<p class="bad">It didn't come to its end.</p>` : `${found.errors.length ? `<h3 class="bad">${count(found.errors.length, "error")}</h3>${list(found.errors)}<p class="quiet">Data races show only once nothing else is wrong.</p>` : "<p>No errors.</p>"}
${found.warnings.length ? `<h3>${count(found.warnings.length, "warning")}</h3>${list(found.warnings)}` : "<p>No warnings.</p>"}`}

${ways?.html ?? `<h2 id="ways">Ways through the app</h2>\n<p>${none("walk", "The ways")}</p>`}

<h2 id="pictures">Pictures</h2>
${!pictures ? `<p>${none("pictures", "The pictures")}</p>` : `<p class="quiet">With the sample's content (Core/Sample.swift). A press on a picture opens it large.</p>
${same.length ? `<p class="bad">Some are exactly the same as another page's, so one of the two doesn't show what it says.</p>` : ""}
${PAGES.map((page) => row(page, ["light", "dark"])).join("\n")}

<h2 id="largest">With the largest text</h2>
${PAGES.filter((page) => page.main).map((page) => row(page, ["largest-text"])).join("\n")}`}

<h2 id="time">Time</h2>
<ul>${(text("times") ?? "").split("\n").filter(Boolean).map((l) => /^(.+) (\d+)$/.exec(l)).map(([, what, s]) => `<li>${what}: ${Math.floor(s / 60)} min ${s % 60} s</li>`).join("")}</ul>
</html>
`;
writeFileSync(join(out, "result/index.html"), html);

// ---------- in short, where the run is ----------

const fence = "```";
const lines = (all) => `${fence}\n${all.slice(0, 60).map((x) => `${x.at || "Xcode"}  ${x.text}${only(x)}`).join("\n")}${all.length > 60 ? `\nand ${all.length - 60} more` : ""}\n${fence}`;
const missing = pictures?.filter((x) => !x.file) ?? [];
const summary = [
  `### ${short}`,
  found?.errors.length && lines(found.errors),
  found?.warnings.length && `<details><summary>${count(found.warnings.length, "warning")}</summary>\n\n${lines(found.warnings)}\n</details>`,
  ways ? ways.summary : none("walk", "The ways"),
  !pictures && none("pictures", "The pictures"),
  missing.length && `Missing:\n${missing.map((x) => `- ${x.page}, ${x.device}, ${x.look}: ${(x.why ?? "").split("\n")[0]}`).join("\n")}`,
  "The page with the pictures is `index.html` in **iphone**, below.",
].filter(Boolean).join("\n\n");
if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${summary}\n`);
console.log(summary);
