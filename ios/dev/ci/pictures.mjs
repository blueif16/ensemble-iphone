// Photographs the app in simulators, filled with `Phone.sample`: every page of pages.mjs on every device, light and dark, and the main ones with the largest
// text. It takes OUT/sim, which build.sh has made:   node ios/dev/ci/pictures.mjs OUT
// OUT/result/pictures/DEVICE/PAGE-LOOK.jpg are the pictures, OUT/pictures.json says of each that isn't there why, and in OUT/result/app lies what the app
// itself said and the system's report when it ended. It ends with 1 when a picture is missing.
//
// The app is started once for all pages and goes to the address in a file (App/Sampled.swift), since on GitHub's Macs a start takes seconds. Whatever ends the
// app is said at the page where it happened, and the next page is tried with a new start.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { DEVICES, LOOKS, PAGES } from "./pages.mjs";
import { MOST, sleep, took } from "./shared.mjs";
import { LATE, appIn, bundleOf, ownKeyboard, ready, reports, run, tools } from "./simulator.mjs";

const out = process.argv[2], from = Date.now(), end = from + MOST * 60e3, by = tools(end), { tool, simctl } = by;
const app = appIn(out), raw = join(out, "raw");

// ---------- the pictures ----------

// All that there should be. Each gets its `file`, or `why` there is none
const all = DEVICES.flatMap(({ folder }) => LOOKS.flatMap((look) =>
  PAGES.filter((page) => look !== "largest-text" || page.main).map((page) => ({ device: folder, look, page: page.name, address: page.address }))));

async function photograph({ folder }, udid) {
  const bundle = await bundleOf(app);
  const file = join(out, `${folder}.at`), ended = new Map();
  let pid, said, before, inARow = 0;
  const lives = () => {
    try { return !!pid && process.kill(pid, 0); } catch { return false; }
  };
  // What the app said last: Swift says there why it ends
  const gone = () => new Error(["the app ended here", ...(existsSync(said) ? readFileSync(said, "utf8").trim().split("\n").slice(-3) : [])].filter(Boolean).join("\n"));

  async function start(look) {
    said = join(out, "result/app", `${folder}-${look}-${Date.now()}.txt`);
    // SIMCTL_CHILD_: for the app's own environment (`simctl help boot`)
    const text = await tool("xcrun", ["simctl", "launch", "--terminate-running-process", `--stderr=${said}`, udid, bundle], { env: { SIMCTL_CHILD_SAMPLE: file } });
    pid = +(/: (\d+)\s*$/.exec(text)?.[1] ?? 0);
    if (!pid) throw new Error(`the app didn't start: ${text.trim()}`);
  }

  async function take({ look, page, address }) {
    const asked = Date.now();
    rmSync(`${file}.shown`, { force: true });
    writeFileSync(file, address);
    if (!lives()) await start(look);
    for (const late = Date.now() + 60e3; !existsSync(`${file}.shown`) || readFileSync(`${file}.shown`, "utf8") !== address; await sleep(100)) {
      if (!lives()) throw gone();
      if (Date.now() > end) throw new Error(LATE);
      if (Date.now() > late) throw new Error("the app didn't show it within a minute");
    }
    if (Date.now() > asked + 1000) console.log(`${folder}, ${look}: ${page} was there after ${((Date.now() - asked) / 1000).toFixed(1)} seconds`);
    // It has come once two pictures are the same, and aren't those of the page before: the screen may be later than the app. What never rests, as a turning
    // ring, is taken as it is then
    await sleep(400);
    const picture = join(raw, folder, `${page}-${look}.png`);
    let last, now, its = 0, old = 0;
    while (its < 6 && old < 15 && !(its > 1 && last.equals(now))) {
      if (now) await sleep(200);
      await simctl("io", udid, "screenshot", picture);
      [last, now] = [now, readFileSync(picture)];
      if (before?.equals(now)) old++; else its++;
    }
    before = now;
    if (lives()) return createHash("sha256").update(now).digest("hex");
    rmSync(picture);
    throw gone();
  }

  mkdirSync(join(raw, folder), { recursive: true });
  mkdirSync(join(out, "result/app"), { recursive: true });
  for (const look of LOOKS) {
    const seen = new Map();
    await simctl("ui", udid, "appearance", look === "dark" ? "dark" : "light");
    if (look === "largest-text") {
      await simctl("ui", udid, "content_size", "accessibility-extra-extra-extra-large");
      pid = 0; // started anew, as by somebody who always has it so
    }
    for (const its of all.filter((x) => x.device === folder && x.look === look)) {
      if (ended.has(its.page)) {
        its.why = `not tried again: ${ended.get(its.page)}`;
        continue;
      }
      try {
        const hash = await take(its);
        its.file = `pictures/${folder}/${its.page}-${look}.jpg`;
        if (seen.has(hash)) its.same = seen.get(hash); // then one of the two isn't what it says
        seen.set(hash, its.page);
        inARow = 0;
      } catch (e) {
        if (e.message === LATE) throw e;
        its.why = e.message;
        if (e.message.startsWith("the app")) {
          ended.set(its.page, e.message);
          pid = 0;
          if (++inARow === 3) throw new Error(`given up after three pages in a row: ${e.message}`);
        }
      }
      console.log(`${folder}, ${look}: ${its.page}${its.why ? `. ${its.why}` : ""}`);
    }
  }
}

// ---------- one device after the other, and while one is photographed the next one starts ----------

await ownKeyboard(by);
const prepare = (device) => device && ready(device, by, app).then((udid) => ({ udid }), (e) => ({ why: e.message }));
let next = prepare(DEVICES[0]);
for (const [i, device] of DEVICES.entries()) {
  let { udid, why } = await next;
  next = prepare(DEVICES[i + 1]);
  if (udid) why = await photograph(device, udid).catch((e) => e.message);
  const over = why?.startsWith("given up");
  for (const x of all) if (!x.file && (over || x.device === device.folder)) x.why ??= why;
  if (why) console.log(`${device.name}: ${why}`);
  if (over) break;
  if (udid) simctl("shutdown", udid).catch(() => {});
}

// ---------- what goes to the page ----------

// Smaller, and as JPEG. Not by `tool`: it has to be done also when the time is up
for (const { folder, width } of DEVICES) {
  const files = all.filter((x) => x.device === folder && x.file).map((x) => join(raw, folder, `${x.page}-${x.look}.png`));
  if (!files.length) continue;
  mkdirSync(join(out, "result/pictures", folder), { recursive: true });
  await run("sips", ["-s", "format", "jpeg", "-s", "formatOptions", "75", "--resampleWidth", `${width}`, ...files, "--out", join(out, "result/pictures", folder)], { maxBuffer: 64e6 });
}
reports(from, join(out, "result/app"));
writeFileSync(join(out, "pictures.json"), JSON.stringify(all));
took(out, "Pictures", from);
const there = all.filter((x) => x.file).length;
console.log(`${there} of ${all.length} pictures`);
process.exit(there === all.length ? 0 : 1);
