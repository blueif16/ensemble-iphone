// Uses the app in a simulator as a person does: starts the tests of ios/Walk/ and does for them what only the Mac can. It takes OUT/sim, which build.sh has
// made:   node ios/dev/ci/walk.mjs OUT [WAY…]      WAY: names of ways.mjs or of a part of them (first, second, small), none means all
// OUT/walk.json is all that they have written down, OUT/result/walk their pictures and what Xcode said. walked.mjs makes the page of it. It ends with 1 when
// a way didn't work or the app ended.
import { spawn } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, openSync, readFileSync, readdirSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { WALKS, sleep, took } from "./shared.mjs";
import { appIn, bundleOf, ownKeyboard, ready, reports, run, tools } from "./simulator.mjs";
import { WAYS } from "./ways.mjs";

const [out, ...names] = process.argv.slice(2), from = Date.now(), end = from + WALKS * 60e3, by = tools(end), { simctl } = by;
const app = appIn(out), products = join(out, "sim/Build/Products"), result = join(out, "result/walk");
const strange = names.filter((n) => !WAYS.some((w) => w.name === n || w.part === n));
if (strange.length) throw new Error(`no such way: ${strange.join(", ")} (ios/dev/ci/ways.mjs)`);
const asked = WAYS.filter((w) => !names.length || names.includes(w.name) || names.includes(w.part));

// What these use of what a new simulator does by itself: the lock screen, widgets, what an agent does there, the photos, the controls (without
// `siriactionsd` WidgetKit ends the extension that has them), the microphone
const needs = ["PosterBoard", "chronod", "liveactivitiesd", "linkd", "siriactionsd", "assetsd", "assetsd.nebulad", "photosface", "corespeechd", "contacts.postersyncd"];
const DEVICES = [
  { name: "iPhone 17 Pro", needs, ways: asked.filter((w) => w.in !== "Small") },
  { name: "iPhone SE (3rd generation)", type: "iPhone-SE-3rd-generation", needs, ways: asked.filter((w) => w.in === "Small") },
].filter((d) => d.ways.length);

// ---------- what a test asks the Mac for ----------

const WISHES = {
  push: async (udid, at, name) => simctl("push", udid, await bundleOf(app), join(at, `app.rings/${name}.apns`)),
  motion: async (udid, _, on) => {
    await simctl("spawn", udid, "defaults", "write", "com.apple.Accessibility", "ReduceMotionEnabled", "-bool", on === "on" ? "true" : "false");
    await simctl("spawn", udid, "notifyutil", "-p", "com.apple.accessibility.cache.reduce.motion").catch(() => {});
  },
};
async function serves(udid, at, isOver) {
  const wishes = join(at, "wishes"), had = new Set();
  for (mkdirSync(wishes, { recursive: true }); !isOver(); await sleep(200)) {
    for (const f of readdirSync(wishes)) {
      if (f.endsWith(".done") || f.startsWith(".") || had.has(f)) continue;
      had.add(f);
      const [what, ...with_] = readFileSync(join(wishes, f), "utf8").split(" ");
      const said = await (WISHES[what] ?? (() => Promise.reject(new Error(`the Mac doesn't know “${what}”`))))(udid, at, ...with_).then(() => "", (e) => e.message);
      // Whole at once, since it is read as soon as it is there
      writeFileSync(join(wishes, `.${f}`), said);
      renameSync(join(wishes, `.${f}`), join(wishes, `${f}.done`));
    }
  }
}

// ---------- the tests ----------

/** Once, before the first way: a simulator that has just been made may need more than a minute for the first start of an app, which is all that XCTest waits for one */
async function starts(udid, at) {
  const bundle = await bundleOf(app);
  await by.tool("xcrun", ["simctl", "launch", udid, bundle], { most: 240, env: { SIMCTL_CHILD_SAMPLE: join(at, "app") } });
  await simctl("terminate", udid, bundle);
}

async function walks({ name, ways }, udid, at) {
  const file = readdirSync(products).find((f) => f.endsWith(".xctestrun"));
  if (!file) throw new Error("Xcode made no test of it (build.sh)");
  // The parts' folders become one
  const log = join(result, `${name}, ${[...new Set(ways.map((w) => w.part))].join(" and ")}.txt`);
  const its = spawn("xcodebuild", ["test-without-building", "-xctestrun", join(products, file), "-destination", `platform=iOS Simulator,id=${udid}`, "-resultBundlePath", `${at}.xcresult`,
    "-parallel-testing-enabled", "NO", "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", "420", "-maximum-test-execution-time-allowance", "420",
    ...ways.map((w) => `-only-testing:EnsembleWalk/${w.in}/test${w.name}`)],
  { env: { ...process.env, TEST_RUNNER_WALK: at }, stdio: ["ignore", openSync(log, "w"), openSync(log, "a")] });
  let over = false;
  const done = new Promise((yes) => its.once("error", yes).once("exit", yes)).then(() => (over = true));
  const late = setTimeout(() => its.kill("SIGKILL"), Math.max(0, end - Date.now()));
  await Promise.all([done, serves(udid, at, () => over)]);
  clearTimeout(late);
}

/** What a way has written down so far: also when it never came to its end */
const lines = (at, { name }) => {
  const file = join(at, `${name}.jsonl`);
  return existsSync(file) ? readFileSync(file, "utf8").split("\n").filter(Boolean).map((l) => JSON.parse(l)) : [];
};

mkdirSync(result, { recursive: true });
await ownKeyboard(by);
const all = [];
for (const [i, device] of DEVICES.entries()) {
  const at = join(out, `walk-${i}`);
  mkdirSync(at, { recursive: true });
  let udid, why;
  try {
    udid = await ready(device, by, app);
    await starts(udid, at).catch((e) => console.log(`${device.name}, the first start: ${e.message}`));
    await walks(device, udid, at);
  } catch (e) { why = e.message; }
  if (why) console.log(`${device.name}: ${why}`);
  for (const w of device.ways) all.push({ ...w, device: device.name, why, lines: lines(at, w) });
  if (udid) await simctl("shutdown", udid).catch(() => {});

  // Smaller, and as JPEG. Not by `simctl`'s clock: it has to be done also when the time is up
  const pictures = readdirSync(at).filter((f) => f.endsWith(".png"));
  if (pictures.length) await run("sips", ["-s", "format", "jpeg", "-s", "formatOptions", "70", "--resampleHeightWidthMax", "1300", ...pictures.map((f) => join(at, f)), "--out", result], { maxBuffer: 64e6 });
  for (const f of readdirSync(at)) if (f.endsWith(".txt")) copyFileSync(join(at, f), join(result, f));
}
const ended = reports(from, join(out, "result/app"));
writeFileSync(join(out, "walk.json"), JSON.stringify({ all, ended }));
took(out, "Ways", from);
const works = (w) => w.lines.at(-1)?.ends && w.lines.every((l) => l.ok !== false || l.ios);
for (const w of all) console.log(`${works(w) ? "works   " : "DOESN'T "} ${w.name}`);
if (ended.length) console.log(`the app ended ${ended.length} times: ${ended.join(", ")}`);
process.exit(all.every(works) && !ended.length ? 0 : 1);
