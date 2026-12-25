// Tries the scripts of a build without Xcode: what they call is pretended (xcodebuild, xcrun simctl and the app in the simulator).
// It takes about a minute, and starts Node and nothing larger:   node --test ios/dev/ci/try.mjs
import assert from "node:assert/strict";
import { execFile, execFileSync } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { only, read } from "./errors.mjs";
import * as pages from "./pages.mjs";
import { partsOf } from "./parts.mjs";
import { walked, why } from "./walked.mjs";
import { STATES, WAYS } from "./ways.mjs";

const here = fileURLToPath(new URL(".", import.meta.url)), ios = join(here, "../.."), { DEVICES, LOOKS, PAGES } = pages;
const root = mkdtempSync(join(tmpdir(), "ensemble-ci-trial-"));
after(() => rmSync(root, { recursive: true }));
const folder = (name) => {
  const at = join(root, name);
  mkdirSync(join(at, "result"), { recursive: true });
  return at;
};
const program = (at, name, text) => {
  mkdirSync(join(at, "bin"), { recursive: true });
  writeFileSync(join(at, "bin", name), text);
  chmodSync(join(at, "bin", name), 0o755);
};
const start = (at, name, args, env = {}) => new Promise((yes) => execFile(name, args, { env: { ...process.env, GITHUB_ACTIONS: "", GITHUB_STEP_SUMMARY: "", PATH: `${join(at, "bin")}:${process.env.PATH}`, ...env } },
  (e, stdout, stderr) => yes({ status: e ? e.code : 0, stdout, stderr })));
const json = (at, name) => JSON.parse(readFileSync(join(at, name), "utf8"));

// ---------- when it runs, and what it takes in ----------

test("nothing starts it but a person, and only where it costs nothing", () => {
  const workflow = readFileSync(join(ios, "../.github/workflows/iphone.yml"), "utf8");
  const on = /\non:\n((?:  .*\n)+)/.exec(workflow)[1];
  assert.deepEqual(on.match(/^  \w+/gm), ["  workflow_dispatch"]);
  assert.doesNotMatch(workflow, /secrets|github\.token|GITHUB_TOKEN/);
  // Every job of it, and what others wrote only at the commit that was read
  assert.equal(workflow.match(/^    if: .*!github\.event\.repository\.private( |$)/gm).length, workflow.match(/^    runs-on: /gm).length);
  assert.ok(workflow.match(/ uses: .*/g).every((x) => /@[0-9a-f]{40} # v/.test(x)));
});
test("every way is in one part of a run, each part is started, and what it found is taken on", () => {
  const workflow = readFileSync(join(ios, "../.github/workflows/iphone.yml"), "utf8");
  const [, asked, walk, pictures, all] = /inputs\.ways != '' && '(.+?)' \|\| inputs\.part == 'walk' && '(.+?)' \|\| inputs\.part == 'pictures' && '(.+?)' \|\| '(.+?)'\)/.exec(workflow).map((x) => x.startsWith("[") && JSON.parse(x));
  assert.deepEqual([asked, walk, pictures, all], [partsOf("all", "Film"), partsOf("walk", ""), partsOf("pictures", ""), partsOf("all", "")]);
  assert.deepEqual(new Set(WAYS.map((w) => w.part)), new Set(walk));
  assert.deepEqual([...workflow.matchAll(/^      (\w+): \$\{\{ steps\.said\.outputs\.\1 \}\}$/gm)].map((x) => x[1]).sort(), [...asked, ...all].sort());
});
test("the scheme that is built takes in every target of the project", () => {
  const { objects, rootObject } = JSON.parse(execFileSync("plutil", ["-convert", "json", "-o", "-", join(ios, "Ensemble.xcodeproj/project.pbxproj")], { encoding: "utf8" }));
  const [app, ...others] = objects[rootObject].targets, needs = (id) => objects[id].dependencies.map((x) => objects[x].target), walk = others.pop();
  assert.equal(objects[app].name, "Ensemble");
  assert.deepEqual(needs(app).sort(), others.sort());
  // What uses the app is built beside it, and never with what people get
  assert.equal(objects[walk].productType, "com.apple.product-type.bundle.ui-testing");
  assert.deepEqual(needs(walk), [app]);
  const scheme = readFileSync(join(ios, "Ensemble.xcodeproj/xcshareddata/xcschemes/Ensemble.xcscheme"), "utf8"), part = (name) => scheme.split(new RegExp(`</?${name}\\b`))[1];
  const named = (text) => [...new Set([...text.matchAll(/BlueprintIdentifier = "(\w+)"/g)].map((x) => x[1]))];
  assert.deepEqual([named(part("BuildAction")), named(part("TestAction")), named(part("ArchiveAction"))], [[app], [walk], []]);
});

// ---------- the pages ----------

test("every screen that has an address is photographed, and what it shows is in the sample", () => {
  const swift = (name) => readFileSync(join(ios, "Ensemble", name), "utf8");
  const parses = swift("App/Way.swift").split("var text")[0];
  // `case ("chat", 4) where … : self = .step(…)`: as many forms as there are, so many have to be photographed
  const forms = [...parses.matchAll(/case \("(\w*)", (\d)(\.\.\.)?\)[^\n]*self = \.(\w+)/g)].map(([, first, parts, more]) => ({ first, parts: +parts, more: !!more }));
  assert.equal(forms.length, (parses.match(/self = \./g) ?? []).length);
  const pages = PAGES.map((p) => p.address.slice(2).split("/"));
  const missing = forms.filter((f) => !pages.some((p) => p[0] === f.first && (f.more ? p.length >= f.parts : p.length === f.parts)));
  assert.deepEqual(missing, [{ first: "new", parts: 2, more: false }]); // the same screen as "new", with the project chosen
  const sample = swift("Core/Sample.swift");
  for (const p of PAGES) {
    const [, id, , step] = p.address.slice(2).split("/").map(decodeURIComponent);
    if (id) assert.ok(sample.includes(`"${id.split("/")[1]}"`), `${p.name}: ${id}`);
    if (step && !p.address.includes("/files/")) assert.ok(sample.includes(`"${step}"`), `${p.name}: ${step}`);
  }
  assert.equal(new Set(PAGES.map((p) => p.name)).size, PAGES.length);
});

// ---------- the ways through the app ----------

test("every way is a test and every test a way, and every state is photographed or has a reason", () => {
  const tests = readdirSync(join(ios, "Walk")).map((f) => readFileSync(join(ios, "Walk", f), "utf8"));
  const found = tests.flatMap((text) => text.split(/\nfinal class /).slice(1).flatMap((its) => [...its.matchAll(/func test(\w+)\(\)/g)].map((x) => `${/^\w+/.exec(its)[0]}/${x[1]}`)));
  assert.deepEqual(found.sort(), WAYS.map((w) => `${w.in}/${w.name}`).sort());
  const swift = tests.join("\n"), listed = Object.values(STATES).flatMap(Object.keys);
  assert.equal(new Set(listed).size, listed.length);
  for (const key of listed) assert.ok(swift.includes(`"${key}"`), `${key} is in no way`);
  for (const [, key] of swift.matchAll(/(?:state: |cannot\(|tries\()"([^"]+)"/g)) assert.ok(listed.includes(key), `${key} isn't in STATES`);
});

// ---------- the errors ----------

const repo = join(ios, "..");
const LOG = `Command line invocation:
    /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild build
${repo}/ios/Ensemble/Screens/Chats.swift:12:9: error: cannot find 'x' in scope
        x.call(error: 1)
        ^
12 |  // an error: not one
${repo}/ios/Ensemble/Screens/Chats.swift:4:1: warning: unused
${repo}/ios/Ensemble/Core/A name.swift:3:1: error: no such member
note: something else
`;
test("each error once, with its file and line, and for which of the two builds", () => {
  const { errors, warnings } = read({ sim: LOG, phone: `${LOG}${repo}/ios/Ensemble/Chat/Z.swift:1:1: error: only there\n` }, { sim: 65, phone: 65 });
  assert.deepEqual(errors.map((e) => [e.at, e.text, e.in.length]), [
    ["ios/Ensemble/Chat/Z.swift:1:1", "only there", 1],
    ["ios/Ensemble/Core/A name.swift:3:1", "no such member", 2],
    ["ios/Ensemble/Screens/Chats.swift:12:9", "cannot find 'x' in scope", 2],
  ]);
  assert.deepEqual(warnings.map((w) => [w.at, w.text]), [["ios/Ensemble/Screens/Chats.swift:4:1", "unused"]]);
});
test("what the linker misses is named, and a failure without a named error shows its last lines", () => {
  const linked = read({ sim: `Undefined symbols for architecture arm64:\n  "_one", referenced from:\n      a in b.o\n  "two()", referenced from:\n      c in d.o\nld: symbol(s) not found for architecture arm64\n` }, { sim: 65 });
  assert.deepEqual(linked.errors.map((e) => e.text), ["nothing has _one", "nothing has two()"]);
  const silent = read({ sim: "one\ntwo\n** BUILD FAILED **\n" }, { sim: 70 });
  assert.equal(silent.errors.length, 1);
  assert.match(silent.errors[0].text, /ended with 70[^]*two\n\*\* BUILD FAILED \*\*$/);
  assert.deepEqual(read({ sim: "** BUILD SUCCEEDED **\n" }, { sim: 0 }), { errors: [], warnings: [] });
});
test("an error that only an extension has says in which, also in a file of the app", () => {
  const step = (target) => `SwiftCompile normal arm64 Compiling\\ A.swift (in target '${target}' from project 'Ensemble')\n    cd ${repo}/ios\n`;
  const at = `${repo}/ios/Ensemble/Look/A.swift:1:1: error:`;
  const { errors } = read({ sim: `${step("EnsembleLive")}${at} no Hue\n${at} both\n${step("Ensemble")}${at} both\n${repo}/ios/Ensemble.xcodeproj: error: no team (in target 'EnsembleShare' from project 'Ensemble')\n`, phone: "" }, { sim: 65, phone: 0 });
  assert.deepEqual(errors.map((e) => e.text + only(e)), ["no team (EnsembleShare, only for the simulator)", "no Hue (EnsembleLive, only for the simulator)", "both (only for the simulator)"]);
});

// ---------- compiling ----------

// Says what it is told to and makes an app with or without the sample's name in it. `alone`: when it is given the app without its extensions
const xcodebuild = (sim, phone, alone) => `#!/bin/zsh
[[ $1 == -version ]] && { echo Xcode 26.6; echo Build version 1; exit }
at=\${@[$@[(i)-derivedDataPath]+1]}; which=$at:t; project=\${@[$@[(i)-project]+1]}
app=$at/Build/Products/some/Ensemble.app; mkdir -p $app
case $which in
  sim) ${sim};;
  phone) ${phone};;
  *) cp $project/project.pbxproj $at.pbxproj; ${alone};;
esac
`;
const compile = async (name, sim, phone, alone = "exit 1") => {
  const at = folder(name);
  program(at, "xcodebuild", xcodebuild(sim, phone, alone));
  return { at, ...(await start(at, join(here, "build.sh"), [at])) };
};
const good = "echo ensemble-sample-1 > $app/Ensemble", clean = "echo nothing > $app/Ensemble";
test("it compiles: no errors, and the next parts may start", async () => {
  const { at, status } = await compile("compiles", `echo '/x/A.swift:1:2: warning: old'; ${good}`, clean);
  assert.equal(status, 0);
  assert.deepEqual(json(at, "errors.json").errors, []);
  assert.match(readFileSync(join(at, "result/errors.txt"), "utf8"), /^no errors, 1 warning, with Xcode 26\.6/);
  assert.match(readFileSync(join(at, "times"), "utf8"), /^Compiling \d+\n$/);
});
const step = (target) => `echo "SwiftCompile normal arm64 /x/A.swift (in target '${target}' from project 'Ensemble')"`;
test("an error in one of the two stops the run and is named", async () => {
  const { at, status } = await compile("fails", good, `${step("Ensemble")}; echo '/x/A.swift:1:2: error: bad'; exit 65`);
  assert.equal(status, 1);
  assert.match(readFileSync(join(at, "result/errors.txt"), "utf8"), /1 error,[^]*\/x\/A\.swift:1:2  bad \(only for the phone\)/);
  assert.ok(!existsSync(join(at, "phone-alone.pbxproj"))); // the app's own errors are known then
});
test("an error in an extension, which keeps Xcode from the app, hides none of the app's", async () => {
  const live = `${step("EnsembleLive")}; echo '/x/Live.swift:1:2: error: bad'; exit 65`;
  const { at, status } = await compile("extension", live, live, `${step("Ensemble")}; echo '/x/App.swift:3:4: error: worse'; exit 65`);
  assert.equal(status, 1);
  assert.match(readFileSync(join(at, "result/errors.txt"), "utf8"), /2 errors,[^]*App\.swift:3:4  worse\n[^]*Live\.swift:1:2  bad \(EnsembleLive\)/);
  // It is a project still, of the app and nothing it would have to wait for
  const { objects, rootObject } = JSON.parse(execFileSync("plutil", ["-convert", "json", "-o", "-", join(at, "sim-alone.pbxproj")], { encoding: "utf8" }));
  const app = objects[objects[rootObject].targets[0]];
  assert.deepEqual(app.dependencies, []);
  assert.deepEqual(app.buildPhases.map((id) => objects[id]).find((x) => x.isa === "PBXCopyFilesBuildPhase").files, []);
  assert.ok(!existsSync(join(ios, "EnsembleAlone.xcodeproj")));
});
test("the sample in the Release build stops the run, and so does a search that wouldn't find it", async () => {
  const leaks = await compile("leaks", good, good), blind = await compile("blind", clean, clean);
  assert.equal(leaks.status, 1);
  assert.match(leaks.stdout, /the sample's content is in the Release build/);
  assert.equal(blind.status, 1);
  assert.match(blind.stdout, /doesn't find the sample in the Debug build/);
});

// ---------- the pictures ----------

// The same scripts with four of the pages: a picture takes the better part of a second, and there are more than a hundred. `left`: seconds for the pictures
function scripts(name, left) {
  const few = join(root, `scripts-${name}/ios/dev/ci`);
  mkdirSync(few, { recursive: true });
  for (const name of ["errors.mjs", "page.mjs", "parts.mjs", "pictures.mjs", "simulator.mjs", "walk.mjs", "walked.mjs", "ways.mjs"]) copyFileSync(join(here, name), join(few, name));
  writeFileSync(join(few, "shared.mjs"), readFileSync(join(here, "shared.mjs"), "utf8").replace(/MOST = [\d.]+;/, `MOST = ${left / 60};`));
  writeFileSync(join(few, "pages.mjs"), Object.entries({ ...pages, PAGES: PAGES.filter((p) => ["inbox", "chats", "projects", "account"].includes(p.name)) })
    .map(([name, its]) => `export const ${name} = ${JSON.stringify(its)};\n`).join(""));
  return few;
}
const few = scripts("page", 0), { PAGES: SOME } = await import(join(few, "pages.mjs"));

// `xcrun simctl` with devices that are there at once. The app is a process that goes to the address in SAMPLE and dies at `dies`; a picture's colour is what it shows.
// `late`: a page that it draws a second after it has gone there, and that the screen has only another second later
const xcrun = (at, { dies, stays, misses, late, slow = 0 }) => `#!${process.execPath}
import { spawn } from "node:child_process";
import { deflateSync, crc32 } from "node:zlib";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, writeFileSync, appendFileSync, openSync } from "node:fs";
const [, does, ...a] = process.argv.slice(2), at = ${JSON.stringify(at)}, look = at + "/" + a[0] + ".look";
const its = ${JSON.stringify(DEVICES.filter((d) => d.folder !== misses))};
appendFileSync(at + "/calls", [does, ...a].join(" ") + "\\n");
const chunk = (type, data) => {
  const b = Buffer.alloc(12 + data.length);
  b.writeUInt32BE(data.length); b.write(type, 4, "latin1"); data.copy(b, 8); b.writeUInt32BE(crc32(b.subarray(4, 8 + data.length)), 8 + data.length);
  return b;
};
if (does === "list") console.log(JSON.stringify({ devices: {
  "com.apple.CoreSimulator.SimRuntime.iOS-26-2": its.map((d) => ({ name: d.name, udid: "old-" + d.folder })),
  "com.apple.CoreSimulator.SimRuntime.iOS-26-10": its.map((d) => ({ name: d.name, udid: d.folder })) } }));
else if (does === "bootstatus") await new Promise((yes) => setTimeout(yes, ${slow}));
else if (does === "ui") writeFileSync(look, a.slice(1).join(" "));
else if (does === "launch") {
  const said = openSync(a.find((x) => x.startsWith("--stderr=")).slice(9), "w");
  const app = spawn(process.execPath, ["--input-type=module", "-e", \`import { readFileSync, writeFileSync } from "node:fs";
    let open; const says = (what, its) => writeFileSync(process.env.SAMPLE + what, its); setTimeout(() => process.exit(), 60e3); setInterval(() => { let now; try { now = readFileSync(process.env.SAMPLE, "utf8"); } catch { return; } if (!now || now === open) return;
      if (now === ${JSON.stringify(dies ?? "")} || ${JSON.stringify(dies)} === "all") { console.error("Fatal error: Index out of range"); process.exit(5); }
      open = now; says(".open", now); if (now !== ${JSON.stringify(late ?? "")}) { says(".shown", now); says(".screen", now); return; }
      setTimeout(() => { says(".shown", now); setTimeout(() => says(".screen", now), 1000); }, 1000); }, 20);\`],
    { detached: true, stdio: ["ignore", "ignore", said], env: { SAMPLE: process.env.SIMCTL_CHILD_SAMPLE } });
  app.unref();
  appendFileSync(at + "/apps", app.pid + "\\n");
  console.log(a.at(-1) + ": " + app.pid);
} else if (does === "io") {
  let open = readFileSync(at + "/" + a[0] + ".at.screen", "utf8");
  if (open === ${JSON.stringify(stays ?? "")}) open = "#/chats";
  const c = createHash("sha256").update(open + readFileSync(look, "utf8")).digest(), w = 1320, h = 400;
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 2;
  const rows = Buffer.alloc(h * (1 + w * 3)); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) c.copy(rows, y * (1 + w * 3) + 1 + x * 3, 0, 3);
  writeFileSync(a.at(-1), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]));
}
`;
function builds(at) {
  const app = join(at, "sim/Build/Products/Debug-iphonesimulator/Ensemble.app");
  mkdirSync(app, { recursive: true });
  writeFileSync(join(app, "Info.plist"), `<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>its.name</string></dict></plist>`);
}
async function photograph(name, how = {}, left = 300) {
  const at = folder(name);
  // The simulator's name is its folder's here, so that `at` finds what the app has opened
  program(at, "xcrun", xcrun(at, how));
  writeFileSync(join(at, "package.json"), '{"type":"module"}');
  builds(at);
  writeFileSync(join(at, "calls"), "");
  const did = await start(at, process.execPath, [join(scripts(name, left), "pictures.mjs"), at]);
  for (const pid of existsSync(join(at, "apps")) ? readFileSync(join(at, "apps"), "utf8").trim().split("\n") : []) {
    try { process.kill(+pid, "SIGKILL"); } catch {}
  }
  assert.ok(existsSync(join(at, "pictures.json")), did.stderr);
  return { at, did, all: json(at, "pictures.json"), calls: readFileSync(join(at, "calls"), "utf8") };
}
const count = SOME.length * 2 + SOME.filter((p) => p.main).length;

// Some at once, since each mostly waits
describe("the pictures", { concurrency: 3 }, () => {
  test("every page on every device, light and dark, the main ones with the largest text, on the newest iOS 26", async () => {
    const { at, did, all, calls } = await photograph("all");
    assert.equal(did.status, 0, did.stdout + did.stderr);
    assert.equal(all.length, count * DEVICES.length);
    for (const d of DEVICES) assert.equal(readdirSync(join(at, "result/pictures", d.folder)).length, count);
    assert.ok(all.every((x) => x.file && !x.same && existsSync(join(at, "result", x.file))));
    assert.doesNotMatch(calls, /old-/);
    assert.equal(calls.match(/^launch/gm).length, DEVICES.length * 2); // once, and once more for the largest text
  });
  test("a page that ends the app says so, isn't tried again, and the others are there", async () => {
    const { all, did } = await photograph("dies", { dies: "#/projects" });
    assert.equal(did.status, 1);
    const missing = all.filter((x) => !x.file);
    assert.deepEqual(new Set(missing.map((x) => x.page)), new Set(["projects"]));
    assert.equal(missing.length, LOOKS.length * DEVICES.length);
    assert.equal(missing[0].why, "the app ended here\nFatal error: Index out of range");
    assert.match(missing[1].why, /^not tried again: the app ended here/);
  });
  test("an app that always ends is given up after three pages, on all devices", async () => {
    const { all, calls } = await photograph("always", { dies: "all" });
    assert.ok(all.every((x) => !x.file && x.why));
    assert.equal(calls.match(/^launch/gm).length, 3);
    assert.match(all.at(-1).why, /^given up after three pages in a row: the app ended here/);
  });
  test("a page that doesn't show itself but another one is flagged", async () => {
    const { all } = await photograph("stays", { stays: "#/projects" });
    assert.deepEqual(new Set(all.filter((x) => x.same).map((x) => `${x.page} ${x.same}`)), new Set(["projects chats"]));
  });
  test("a page that comes late is waited for, also when the app has drawn it and the screen hasn't", async () => {
    const { all, did } = await photograph("comes late", { late: "#/projects" });
    assert.equal(did.status, 0, did.stdout + did.stderr);
    assert.deepEqual(all.filter((x) => x.same), []);
    assert.match(did.stdout, /^small, light: projects was there after 1\.\d seconds$/m);
  });
  test("without one of the simulators the others are photographed", async () => {
    const { all } = await photograph("misses", { misses: "small" });
    assert.deepEqual(new Set(all.filter((x) => !x.file).map((x) => x.device)), new Set(["small"]));
    assert.match(all.find((x) => x.device === "small").why, /no simulator called iPhone 17e/);
  });
  test("when the time is up it ends, keeps what it has and says so at the rest", async () => {
    const { all, did } = await photograph("late", { slow: 500 }, 8);
    assert.equal(did.status, 1);
    assert.ok(all[0].file);
    assert.equal(all.at(-1).why, "there was no time left for it");
    const none = await photograph("later", {}, -5);
    assert.ok(none.all.every((x) => x.why === "there was no time left for it"));
  });
});

// ---------- the ways ----------

// `xcodebuild test-without-building` with tests that write down what theirs would: Film works and asks the Mac for something, Choice finds something wrong and
// Permission ends in the middle. Share fails on what is iOS's own
const tests = `#!${process.execPath}
import { copyFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
const at = process.env.TEST_RUNNER_WALK, args = process.argv.slice(2), sleep = (ms) => new Promise((yes) => setTimeout(yes, ms));
if (args[0] !== "test-without-building" || !existsSync(args[args.indexOf("-xctestrun") + 1])) process.exit(64);
const picture = (name) => { copyFileSync(${JSON.stringify(join(ios, "Ensemble/Resources/Sky/moon.png"))}, join(at, name)); return name; };
const wish = async (words) => { writeFileSync(join(at, "wishes/one"), words); while (!existsSync(join(at, "wishes/one.done"))) await sleep(20); const said = readFileSync(join(at, "wishes/one.done"), "utf8"); writeFileSync(join(at, "said"), said); };
const did = (name, its) => ({ did: "Press <" + name + ">", sees: "What comes", ok: true, picture: picture(name + "-01.png"), ...its });
const WHAT = {
  Film: async () => { await wish("motion on"); return [did("Film", { state: "step-note" }), { ends: true }]; },
  Choice: () => { writeFileSync(join(at, "Choice-01.txt"), "tree"); return [did("Choice", { ok: false, why: "“Submit” isn't there", tree: "Choice-01.txt", state: "chat-picked" }), { ends: true }]; },
  Permission: () => [did("Permission", {})],
  Share: () => [did("Share", { ok: false, ios: true, why: "Photos shows no photo", state: "share" }), { state: "share", cannot: "didn't get there" }, { ends: true }],
  Order: () => [{ order: "Inbox", items: ["Inbox, button"], picture: picture("Order-01.png") }, { ends: true }],
};
for (const one of args.filter((x) => x.startsWith("-only-testing:"))) {
  const name = one.split("/").at(-1).replace("test", "");
  writeFileSync(join(at, name + ".jsonl"), [{ begins: true }, ...(await WHAT[name]?.() ?? [{ ends: true }])].map((x) => JSON.stringify(x) + "\\n").join(""));
}
process.exit(65);
`;
// `sticks`: this fails the first time
const phones = (at, has, sticks) => `#!/bin/zsh
print -r -- "\${@:2}" >> ${at}/calls
[[ $2 == "${sticks}" && ! -e "${at}/stuck" ]] && { touch "${at}/stuck"; print -u2 "it is stuck"; exit 1 }
case $2 in
  list) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-2":[${has.map((name) => `{"name":"${name}","udid":"had"}`).join()}]}}';;
  create) echo made;;
esac
`;
async function goes(name, { has = ["iPhone 17 Pro"], sticks } = {}, ...ways) {
  const at = folder(name);
  program(at, "xcodebuild", tests);
  program(at, "xcrun", phones(at, has, sticks));
  writeFileSync(join(at, "package.json"), '{"type":"module"}');
  builds(at);
  writeFileSync(join(at, "sim/Build/Products/Ensemble_iphonesimulator26.5-arm64.xctestrun"), "");
  const did = await start(at, process.execPath, [join(scripts(name, 300), "walk.mjs"), at, ...ways]);
  return { at, did, its: existsSync(join(at, "walk.json")) ? json(at, "walk.json").all : [], calls: readFileSync(join(at, "calls"), { encoding: "utf8", flag: "a+" }) };
}
test("the ways are gone, the small phone is made, the Mac does what a test asks for, and what didn't work is told", async () => {
  const { at, did, its, calls } = await goes("walks");
  assert.equal(did.status, 1);
  assert.equal(its.length, WAYS.length, did.stderr);
  assert.match(calls, /^create iPhone SE \(3rd generation\) com\.apple\.CoreSimulator\.SimDeviceType\.iPhone-SE-3rd-generation com\.apple\.CoreSimulator\.SimRuntime\.iOS-26-2$/m);
  assert.match(calls, /^spawn had defaults write com\.apple\.Accessibility ReduceMotionEnabled -bool true$/m);
  assert.equal(readFileSync(join(at, "walk-0/said"), "utf8"), "");
  assert.deepEqual(its.map((w) => [w.name, why(w)]).filter(([, x]) => x), [["Choice", "Press <Choice>: “Submit” isn't there"], ["Permission", "it was ended after “Press <Permission>”"]]);
  const { html, short } = walked(json(at, "walk.json"));
  assert.match(short, new RegExp(`^${WAYS.length - 2} of ${WAYS.length} ways work, 1 of \\d+ states$`));
  for (const [, src] of html.matchAll(/<img src="([^"]+)"/g)) assert.ok(existsSync(join(at, "result", src)), src);
  assert.match(html, /Press &#60;Film&#62;/);
  assert.match(html, /didn't get there<\/p><figcaption><i>The share sheet/);
  assert.match(html, /<ol><li>Inbox, button<\/li><\/ol>/);
});
test("only the ways that are asked for, and none that there isn't", async () => {
  const some = await goes("some", {}, "Film", "Order");
  assert.equal(some.did.status, 0, some.did.stderr);
  assert.deepEqual(some.its.map((w) => w.name), ["Film", "Order"]);
  assert.doesNotMatch(some.calls, /^create/m);
  const none = await goes("none", {}, "Flim");
  assert.equal(none.did.status, 1);
  assert.match(none.did.stderr, /no such way: Flim/);
});
test("without the simulator each way says why it wasn't gone", async () => {
  const { its, did } = await goes("no phone", { has: [] });
  assert.equal(did.status, 1);
  assert.match(why(its[0]), /no simulator called iPhone 17 Pro/);
  assert.equal(why(its.at(-1)), null); // the small one is made
});

test("the app has been open once before the first way, and the ways are gone also when it wasn't", async () => {
  // What a test asks the Mac for comes later than all that was done before the tests
  assert.match((await goes("first-start", {}, "Film")).calls, /^install had [^]*^launch had its\.name$[^]*^terminate had its\.name$[^]*^spawn had defaults write com\.apple\.Accessibility/m);
  const { did } = await goes("no-first-start", { sticks: "launch" }, "Film");
  assert.equal(did.status, 0, did.stdout + did.stderr);
  assert.match(did.stdout, /^iPhone 17 Pro, the first start: .*it is stuck/m);
});

test("a simulator that gets stuck before the app is in it is started once more", async () => {
  for (const sticks of ["bootstatus", "status_bar", "install"]) {
    const { did, calls } = await goes(`stuck-${sticks}`, { sticks }, "Film");
    assert.equal(did.status, 0, did.stdout + did.stderr);
    assert.match(calls, /^bootstatus had -b$[^]*^shutdown had$[^]*^bootstatus had -b$[^]*^install had /m);
  }
});

// ---------- the parts together ----------

test("what the parts found is one again, and a part that never came fails it and is named at each of its ways", async () => {
  const compiled = { errors: [], warnings: [] }, outputs = {};
  for (const part of ["first", "second", "small"]) {
    const { at, its } = await goes(`part-${part}`, {}, part);
    assert.deepEqual(its.map((w) => w.name), WAYS.filter((w) => w.part === part).map((w) => w.name));
    writeFileSync(join(at, "errors.json"), JSON.stringify(compiled));
    const file = join(at, "outputs"), did = await start(at, process.execPath, [join(here, "parts.mjs"), "says", at, part], { GITHUB_OUTPUT: file });
    assert.equal(did.status, 0, did.stderr);
    outputs[part] = /^\w+=(.+)\n$/.exec(readFileSync(file, "utf8"))[1];
  }
  // Two parts put their pictures and what Xcode said into one folder later
  const files = ["first", "second", "small"].flatMap((part) => readdirSync(join(root, `part-${part}`, "result/walk")));
  assert.equal(new Set(files).size, files.length);
  const joins = async (name, env) => {
    const at = folder(name), did = await start(at, process.execPath, [join(here, "parts.mjs"), "joins", at], { GITHUB_OUTPUT: join(at, "outputs"), ...env });
    return { did, all: json(at, "walk.json").all, at, whole: readFileSync(join(at, "outputs"), "utf8") };
  };
  const whole = await joins("joined", { PART: "walk", PARTS: JSON.stringify(outputs) });
  assert.deepEqual([whole.did.status, whole.whole], [1, "whole=true\n"], whole.did.stderr);
  assert.deepEqual(whole.all.map((w) => w.name), WAYS.map((w) => w.name));
  assert.deepEqual(whole.all.filter(why).map((w) => w.name), ["Choice", "Permission"]); // that alone fails it
  assert.deepEqual(json(whole.at, "errors.json"), compiled);
  assert.match(readFileSync(join(whole.at, "times"), "utf8"), /^first: Ways \d+\nsecond: Ways \d+\nsmall: Ways \d+\n$/);
  const some = await joins("one lacks", { PART: "all", PARTS: JSON.stringify({ ...outputs, second: undefined }) });
  assert.deepEqual([some.did.status, some.whole], [1, "whole=false\n"]);
  assert.match(some.did.stdout, /nothing came: pictures, second$/m);
  assert.equal(some.all.length, WAYS.length);
  assert.ok(some.all.filter((w) => w.part === "second").every((w) => /didn't come to its end/.test(why(w))));
  const named = await goes("part-asked", {}, "Film");
  writeFileSync(join(named.at, "errors.json"), JSON.stringify(compiled));
  await start(named.at, process.execPath, [join(here, "parts.mjs"), "says", named.at, "asked"], { GITHUB_OUTPUT: join(named.at, "outputs") });
  const film = readFileSync(join(named.at, "outputs"), "utf8").trim().slice("asked=".length);
  const one = await joins("only one", { PART: "all", WAYS: "Film", PARTS: JSON.stringify({ asked: film }) });
  assert.deepEqual([one.did.status, one.whole, one.all.map((w) => w.name)], [0, "whole=true\n", ["Film"]], one.did.stderr);
  // Pictures that are missing fail it too, and an error
  const lacks = async (name, files) => {
    const at = folder(name);
    for (const [file, its] of Object.entries(files)) writeFileSync(join(at, file), JSON.stringify(its));
    await start(at, process.execPath, [join(here, "parts.mjs"), "says", at, "pictures"], { GITHUB_OUTPUT: join(at, "outputs") });
    const did = await start(at, process.execPath, [join(here, "parts.mjs"), "joins", at], { PART: "pictures", PARTS: JSON.stringify({ pictures: readFileSync(join(at, "outputs"), "utf8").trim().slice("pictures=".length) }) });
    return did.status;
  };
  const bad = { errors: [{ kind: "error", at: "", text: "bad", in: ["sim"], targets: [] }], warnings: [] };
  assert.equal(await lacks("all pictures", { "errors.json": compiled, "pictures.json": [{ file: "a.jpg" }] }), 0);
  assert.equal(await lacks("a picture lacks", { "errors.json": compiled, "pictures.json": [{ file: "a.jpg" }, { why: "late" }] }), 1);
  assert.equal(await lacks("no pictures", { "errors.json": compiled }), 1);
  assert.equal(await lacks("an error", { "errors.json": bad, "pictures.json": [{ file: "a.jpg" }] }), 1);
});

// ---------- the page ----------

test("the page has the errors, or the pictures with what is missing, and holds signs of any kind", async () => {
  const git = execFileSync("git", ["rev-parse", "--absolute-git-dir"], { cwd: here, encoding: "utf8" }).trim();
  const page = async (at) => {
    const summary = join(at, "summary");
    const did = await start(at, process.execPath, [join(few, "page.mjs"), at], { GITHUB_STEP_SUMMARY: summary, GIT_DIR: git });
    assert.equal(did.status, 0, did.stderr);
    return { html: readFileSync(join(at, "result/index.html"), "utf8"), summary: readFileSync(summary, "utf8") };
  };
  const failed = join(root, "fails"), good = join(root, "dies");
  writeFileSync(join(failed, "errors.json"), JSON.stringify({ errors: [{ kind: "error", at: "A.swift:1:2", text: "'Array<Int>' & \"x\"", in: ["sim"], targets: ["Ensemble"] }], warnings: [] }));
  const one = await page(failed);
  assert.match(one.html, /'Array&#60;Int&#62;' &#38; &#34;x&#34; \(only for the simulator\)/);
  assert.match(one.html, /The pictures weren't started: the app has to compile first/);
  assert.match(one.html, /The ways weren't started: the app has to compile first/);
  assert.match(one.summary, /^### 1 error, no warnings\n[^]*A\.swift:1:2/);

  writeFileSync(join(good, "errors.json"), JSON.stringify({ errors: [], warnings: [] }));
  copyFileSync(join(root, "walks/walk.json"), join(good, "walk.json"));
  const two = await page(good);
  const total = count * DEVICES.length, missing = LOOKS.length * DEVICES.length;
  const pictures = [...two.html.matchAll(/<img src="(pictures\/[^"]+)"/g)];
  assert.equal(pictures.length, total - missing);
  for (const [, src] of pictures) assert.ok(existsSync(join(good, "result", src)), src);
  assert.match(two.html, /the app ended here\nFatal error: Index out of range/);
  assert.match(two.summary, /\| doesn't \| Answer a question with a choice\. Press <Choice>/);
  assert.match(two.summary, new RegExp(`^### no errors, no warnings, \\d+ of \\d+ ways work, \\d+ of \\d+ states, ${total - missing} of ${total} pictures\n`));
  assert.match(two.summary, /- projects, small, dark: not tried again/);
});
